package SiteLinks;

# Copyright (c) 2025-2026, David Uhden Collado
#
# Permission to use, copy, modify, and distribute this software
# for any purpose with or without fee is hereby granted, provided
# that the above copyright notice and this permission notice
# appear in all copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL
# WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED
# WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE
# AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR
# CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
# LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT,
# NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN
# CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
#

use strict;
use warnings;
use Socket qw(AF_INET AF_INET6 SOCK_STREAM NI_NUMERICHOST NI_NUMERICSERV
  getaddrinfo getnameinfo inet_pton);

sub addresses {
    my ($host) = @_;
    my ( $error, @records ) =
      getaddrinfo( "$host.", undef, { socktype => SOCK_STREAM } );
    return if $error;
    my @addresses;
    for my $record (@records) {
        my ( $err, $ip ) =
          getnameinfo( $record->{addr}, NI_NUMERICHOST | NI_NUMERICSERV );
        return if $err;
        push @addresses, $ip;
    }
    return @addresses;
}

# Admit global unicast only. Reject special-purpose and transition ranges
# conservatively, including mapped addresses, rather than normalizing them.
sub public_address {
    my ($ip) = @_;
    my $v4 = inet_pton( AF_INET, $ip );
    if ( defined $v4 ) {
        return 0 unless join( '.', unpack 'C4', $v4 ) eq $ip;
        my ( $a, $b, $c ) = unpack 'C3', $v4;
        return 0 if !$a || $a == 10 || $a == 127 || $a >= 224;
        return 0 if $a == 100 && $b >= 64 && $b < 128;
        return 0 if $a == 169 && $b == 254;
        return 0 if $a == 172 && $b >= 16 && $b < 32;
        return 0 if $a == 192 && ( $b == 168 ||
            "$b.$c" =~ /\A(?:0\.0|0\.2|31\.196|52\.193|88\.99|175\.48)\z/ );
        return 0 if $a == 198 && ( $b == 18 || $b == 19 || ( $b == 51 && $c == 100 ) );
        return 0 if $a == 203 && $b == 0 && $c == 113;
        return 1;
    }
    my $v6 = inet_pton( AF_INET6, $ip );
    return 0 unless defined $v6;
    my ( $a, $b, $c ) = unpack 'n3', $v6;
    return 0 unless $a >= 0x2000 && $a < 0x4000;
    return 0 if $a == 0x2001 && ( $b < 0x0200 || $b == 0x0db8 );
    return 0 if $a == 0x2002 || $a == 0x3ffe;
    return 0 if $a == 0x3fff && $b < 0x1000;
    return 0 if $a == 0x2620 && $b == 0x004f && $c == 0x8000;
    return 1;
}

# Refuse proxy configurations instead of resolving one route and requesting
# another. Do not send local, onion or I2P names to the system resolver.
sub curl_args {
    my ( $url, $lookup ) = @_;
    return if grep { length( $ENV{$_} // q{} ) }
      qw(http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY);
    return if length($url) > 8192 || $url =~ /[\x00-\x20\x7f\\<>"'`]/;
    return unless $url =~ m{\A(https?)://(\[[0-9a-f:.]+\]|[a-z0-9.-]+)(?::([1-9][0-9]{0,4}))?(?:[/?#]|\z)}iaa;
    my ( $scheme, $host, $port ) = ( lc($1), lc($2), $3 );
    $port //= $scheme eq 'https' ? 443 : 80;
    return if $port > 65535;
    my @args = (
        'curl', '--disable', '--globoff', '--silent', '--show-error',
        '--proto', '=http,https', '--connect-timeout', '8', '--max-time', '20',
        '--user-agent', 'validate-website-link-checker/1.0',
    );
    if ( $host =~ /\A\[(.+)\]\z/ ) {
        my $ip = $1;
        return unless index( $ip, ':' ) >= 0 && public_address($ip);
    }
    elsif ( $host =~ /\A[0-9.]+\z/ ) {
        return unless public_address($host);
    }
    else {
        return if length($host) > 253 || $host !~ /\.[a-z][a-z0-9-]*\z/;
        return if $host =~ /\.(?:onion|i2p|local|localhost|internal|arpa|invalid|test|alt)\z/;
        for my $label ( split /\./, $host ) {
            return unless $label =~ /\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/;
        }
        my @ips = $lookup->($host);
        return if !@ips || grep { !public_address($_) } @ips;
        my @pins = map { index( $_, ':' ) >= 0 ? "[$_]" : $_ } @ips;
        push @args, '--resolve', join( ':', $host, $port, join( ',', @pins ) );
    }
    return @args;
}

sub check {
    my ( $url, $capture, $lookup ) = @_;
    $lookup //= \&addresses;
    $url = "https:$url" if $url =~ m{\A//};
    my %visited;
    my $blocked = { ok => 0, code => 'blocked', blocked => 1, effective => $url };
    for ( 0 .. 5 ) {
        return $blocked if $visited{$url}++;
        my @args = curl_args( $url, $lookup );
        return $blocked unless @args;
        my ( $rc, $out ) = $capture->(
            @args, '--output', '/dev/null', '--write-out',
            "%{http_code}\t%{redirect_url}", '--url', $url
        );
        return { ok => 0, code => '000', effective => $url }
          if $rc || !defined($out) || $out !~ /\A([0-9]{3})\t([^\r\n]*)\z/;
        my ( $code, $target ) = ( $1, $2 );
        if ( $code =~ /\A30[12378]\z/ ) {
            # No automatic redirects. Parse, resolve and pin each HTTPS hop.
            return $blocked unless $target =~ m{\Ahttps://}iaa;
            $url = $target;
            next;
        }
        my $ok = $code =~ /\A(?:2[0-9]{2}|401|403|405|418|429)\z/ ? 1 : 0;
        return { ok => $ok, code => $code, effective => $url };
    }
    return $blocked;
}

# Derive automatic edits exclusively from the authored link. Review
# remote suggestions separately, even for redirects on the same origin.
sub automatic_edit {
    my ( $old, $candidate ) = @_;
    return 0 unless defined $candidate && $candidate =~ m{\Ahttps://}i;
    my $local = $old;
    $local =~ s{\Ahttp://}{https://}i;
    $local = "https:$local" if $local =~ m{\A//};
    return 1 if $candidate eq $local;
    return 0 if $local =~ /[?#]/ || $local =~ m{/\z};
    return $candidate eq "$local/" ? 1 : 0;
}

1;
