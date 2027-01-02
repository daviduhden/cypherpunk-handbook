#!/usr/bin/perl

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../scripts";
use SiteLinks ();
use Test::More;

# All DNS answers and transfers are synthetic. Do not start curl.
local %ENV = %ENV;
delete @ENV{qw(http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY)};
my @requests;
my @replies;
my $capture = sub {
    push @requests, [@_];
    return ( 0, shift @replies );
};
my $lookup = sub { return ( '1.1.1.1', '2606:4700:4700::1111' ) };
my $url = 'https://docs.example/page';

@replies = ( "302\t$url/", "200\t" );
my $result = SiteLinks::check( $url, $capture, $lookup );
ok( $result->{ok}, 'valid HTTPS redirect' );
is( $result->{effective}, "$url/", 'resolved URL' );
is( scalar @requests, 2, 'one checked transfer for each hop' );
for my $request (@requests) {
    is( $request->[1], '--disable', 'ignore implicit curl config' );
    ok( !grep( { $_ eq '-L' || $_ eq '--location' } @$request ), 'explicit redirect handling' );
    ok( grep( { $_ eq 'docs.example:443:1.1.1.1,[2606:4700:4700::1111]' } @$request ),
        'pin IPv4 and IPv6 addresses' );
}

@requests = ();
for my $ip (qw(127.0.0.1 192.168.10.1 169.254.1.1 100.64.0.1 ::1 fe80::1 fc00::1 ::ffff:127.0.0.1)) {
    my $mixed = sub { return ( '1.1.1.1', $ip ) };
    ok( SiteLinks::check( $url, $capture, $mixed )->{blocked}, 'reject mixed DNS answers' );
}
{
    local $ENV{HTTPS_PROXY} = 'configured';
    ok( SiteLinks::check( $url, $capture, $lookup )->{blocked}, 'preserve proxy boundaries' );
}
for my $name (qw(localhost service.onion service.i2p)) {
    my $no_dns = sub { die 'unexpected lookup' };
    ok( SiteLinks::check( "https://$name/", $capture, $no_dns )->{blocked}, 'skip local names' );
}
is( scalar @requests, 0, 'no connection for blocked names or addresses' );

for my $next ( 'http://docs.example/page', 'https://docs.local/', $url ) {
    @requests = ();
    @replies = ("301\t$next");
    ok( SiteLinks::check( $url, $capture, $lookup )->{blocked}, 'refuse an unsafe hop or a loop' );
    is( scalar @requests, 1, 'stop before the next transfer' );
}

ok( SiteLinks::automatic_edit( 'http://docs.example/page', $url ), 'permit local upgrade' );
ok( SiteLinks::automatic_edit( $url, "$url/" ), 'permit trailing slash' );
for my $next ( 'https://other.example/', "$url?remote", "$url/other", "$url\"" ) {
    ok( !SiteLinks::automatic_edit( $url, $next ), 'remote suggestions stay in the report' );
}

done_testing();
