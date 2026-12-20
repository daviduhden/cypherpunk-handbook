#!/usr/bin/perl
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use File::Temp qw(tempdir);
use TestSite qw(run spew);

# Simulate Git even for local commands. Never access a repository or network.
my $tmp = tempdir( CLEANUP => 1 );
spew( "$tmp/git", <<'SH' );
#!/bin/sh
case "$1" in
    symbolic-ref) echo refs/heads/main ;;
    rev-parse) echo "$CHECKOUT" ;;
    diff) exit 0 ;;
    ls-files) printf '%s\0' "$TREE" ;;
    ls-remote)
        [ "$TIP" != error ] || exit 2
        printf '%s\trefs/heads/main\n' "$TIP"
        ;;
    *) exit 99 ;;
esac
SH
chmod 0755, "$tmp/git" or die "chmod: $!";
local $ENV{PATH}              = "$tmp:$ENV{PATH}";
local $ENV{RUNNER_TEMP}       = $tmp;
local $ENV{GITHUB_REPOSITORY} = 'owner/site';
local $ENV{GITHUB_REF}        = 'refs/heads/main';
local $ENV{GITHUB_SHA}        = 'initial';
local $ENV{CHECKOUT}          = 'initial';
local $ENV{TREE}              = 'unchanged';
local $ENV{TIP}               = 'initial';
my $guard = "$FindBin::Bin/../.github/scripts/check-archive-source.sh";

is( run( 'sh', $guard, 'start' )->{status}, 0, 'matching checkout' );
$ENV{CHECKOUT} = 'rewritten';
is( run( 'sh', $guard, 'publish' )->{status}, 0, 'same inputs after filtering' );
isnt( run( 'sh', $guard, 'start' )->{status}, 0, 'wrong checkout' );
$ENV{CHECKOUT} = 'initial';
for my $phase (qw(start publish)) {
    for my $tip ( 'changed', 'error', q{} ) {
        local $ENV{TIP} = $tip;
        isnt( run( 'sh', $guard, $phase )->{status}, 0, "$phase rejects tip [$tip]" );
    }
    local $ENV{GITHUB_REF} = 'refs/heads/other';
    isnt( run( 'sh', $guard, $phase )->{status}, 0, "$phase rejects other branch" );
}
$ENV{TREE} = 'changed';
isnt( run( 'sh', $guard, 'publish' )->{status}, 0, 'reject changed inputs' );
done_testing();
