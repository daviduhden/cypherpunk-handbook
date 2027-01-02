#!/usr/bin/perl
# Functional tests for the shell maintenance scripts using controlled
# stubs, so no real audio/image conversion is performed.

use strict;
use warnings;

use FindBin;
use Cwd qw(getcwd);
use lib "$FindBin::Bin/lib";
use Test::More;
use TestSite   qw(script run run_input slurp spew);
use File::Temp qw(tempdir);

my $sh = -x '/bin/sh' ? '/bin/sh' : 'sh';

sub mkstubs {
    my (%files) = @_;
    my $bin = tempdir( CLEANUP => 1 );
    for my $name ( keys %files ) {
        spew( "$bin/$name", $files{$name} );
        chmod 0755, "$bin/$name";
    }
    return $bin;
}

my $pandoc_ok = "#!/bin/sh\necho 'some text'\n";
my $espeak_ok =
    "#!/bin/sh\ncat >/dev/null\n"
  . "while [ \$# -gt 0 ]; do case \"\$1\" in -w) shift; : >\"\$1\";; esac; shift; done\n";
my $ffmpeg_ok =
  "#!/bin/sh\nlast=\nfor a in \"\$@\"; do last=\$a; done\nprintf ogg >\"\$last\"\n";
my $rsvg_ok =
"#!/bin/sh\nout=\nfor a in \"\$@\"; do case \"\$a\" in --output=*) out=\${a#--output=};; esac; done\n: >\"\$out\"\n";

# ------------------------------------------------------------------
# html2ogg.sh
# ------------------------------------------------------------------
{
    my $bin = mkstubs(
        pandoc      => $pandoc_ok,
        'espeak-ng' => $espeak_ok,
        ffmpeg      => $ffmpeg_ok,
    );
    my $dir  = tempdir( CLEANUP => 1 );
    my $tmpd = tempdir( CLEANUP => 1 );
    spew( "$dir/a.html", "<html><body><p>hi</p></body></html>\n" );

    local $ENV{PATH}   = "$bin:" . ( $ENV{PATH} // q{} );
    local $ENV{TMPDIR} = $tmpd;

    my $r = run_input( "1\n", $sh, script('html2ogg.sh'), "$dir/a.html" );
    is( $r->{status}, 0, 'html2ogg succeeds' )
      or diag( $r->{stdout} . $r->{stderr} );
    ok( -f "$dir/a.ogg", 'output .ogg created' );
    like( $r->{stdout}, qr/\[OK\]/sm, 'reports success' );

    opendir my $dh, $tmpd or die $!;
    my @remaining = grep { !/^\.\.?$/s } readdir $dh;
    closedir $dh;
    is_deeply( \@remaining, [], 'temporary file cleaned up' );
}

# Exercise a literal option-like filename and same-directory replacement.
{
    my $bin = mkstubs(
        pandoc => <<'SH',
#!/bin/sh
[ "$4" = "./-chapter one.html" ] || exit 3
echo 'some text'
SH
        'espeak-ng' => $espeak_ok,
        ffmpeg => $ffmpeg_ok,
    );
    my $dir = tempdir( CLEANUP => 1 );
    my $converter = script('html2ogg.sh');
    my $cwd = getcwd();
    local $ENV{PATH} = "$bin:$ENV{PATH}";
    chdir $dir or die $!;
    spew( '-chapter one.html', '<p>text</p>' );
    spew( '-chapter one.ogg', 'prior' );
    my $r = run_input( "1\n", $sh, $converter, '-chapter one.html' );
    is( $r->{status}, 0, 'option-like input is a single local path' );
    is( slurp('-chapter one.ogg'), 'ogg', 'the completed recording replaces the old one' );
    chdir $cwd or die $!;
}

{
    my $bin = mkstubs(
        pandoc => $pandoc_ok,
        'espeak-ng' => $espeak_ok,
        ffmpeg => $ffmpeg_ok,
    );
    my $dir = tempdir( CLEANUP => 1 );
    local $ENV{PATH} = "$bin:$ENV{PATH}";
    spew( "$dir/chapter.html", '<p>text</p>' );
    spew( "$dir/prior.ogg", 'prior' );
    symlink 'prior.ogg', "$dir/chapter.ogg" or die $!;
    my $r = run_input( "2\n", $sh, script('html2ogg.sh'), "$dir/chapter.html" );
    isnt( $r->{status}, 0, 'reject a linked destination' );
    is( slurp("$dir/prior.ogg"), 'prior', 'the prior recording is intact' );
}

# A failed encoder cannot replace a completed recording.
{
    my $bin = mkstubs(
        pandoc => $pandoc_ok,
        'espeak-ng' => $espeak_ok,
        ffmpeg => "#!/bin/sh\nexit 2\n",
    );
    my $dir = tempdir( CLEANUP => 1 );
    local $ENV{PATH} = "$bin:$ENV{PATH}";
    spew( "$dir/chapter.html", '<p>text</p>' );
    spew( "$dir/chapter.ogg", 'prior' );
    my $r = run_input( "1\n", $sh, script('html2ogg.sh'), "$dir/chapter.html" );
    isnt( $r->{status}, 0, 'encoder failure aborts' );
    is( slurp("$dir/chapter.ogg"), 'prior', 'keep the last good output' );
}

# html2ogg: pandoc failure aborts without producing output
{
    my $bin = mkstubs(
        pandoc      => "#!/bin/sh\necho boom >&2\nexit 2\n",
        'espeak-ng' => $espeak_ok,
        ffmpeg      => $ffmpeg_ok,
    );
    my $dir  = tempdir( CLEANUP => 1 );
    my $tmpd = tempdir( CLEANUP => 1 );
    spew( "$dir/b.html", "<html><body>x</body></html>\n" );
    local $ENV{PATH}   = "$bin:" . ( $ENV{PATH} // q{} );
    local $ENV{TMPDIR} = $tmpd;

    my $r = run_input( "1\n", $sh, script('html2ogg.sh'), "$dir/b.html" );
    isnt( $r->{status}, 0, 'pandoc failure aborts' );
    ok( !-e "$dir/b.ogg", 'no output produced on failure' );
}

# html2ogg: invalid language option is rejected
{
    my $bin = mkstubs(
        pandoc      => $pandoc_ok,
        'espeak-ng' => $espeak_ok,
        ffmpeg      => $ffmpeg_ok,
    );
    my $dir = tempdir( CLEANUP => 1 );
    spew( "$dir/c.html", "<html><body>x</body></html>\n" );
    local $ENV{PATH} = "$bin:" . ( $ENV{PATH} // q{} );
    my $r = run_input( "9\n", $sh, script('html2ogg.sh'), "$dir/c.html" );
    isnt( $r->{status}, 0, 'invalid option rejected' );
    like( $r->{stderr}, qr/Invalid option/sm, 'message' );
}

# html2ogg: missing dependency is reported (empty PATH)
{
    my $empty = tempdir( CLEANUP => 1 );
    my $dir   = tempdir( CLEANUP => 1 );
    spew( "$dir/d.html", "<html><body>x</body></html>\n" );
    local $ENV{PATH} = $empty;
    my $r = run_input( "1\n", $sh, script('html2ogg.sh'), "$dir/d.html" );
    isnt( $r->{status}, 0, 'missing dependency fails' );
    like( $r->{stderr}, qr/is not installed/sm, 'message' );
}

# ------------------------------------------------------------------
# svg2png.sh
# ------------------------------------------------------------------
{
    my $bin = mkstubs( 'rsvg-convert' => $rsvg_ok );
    my $dir = tempdir( CLEANUP => 1 );
    spew( "$dir/a.svg", "<svg xmlns='http://www.w3.org/2000/svg'/>\n" );
    local $ENV{PATH} = "$bin:" . ( $ENV{PATH} // q{} );

    my $r = run( $sh, script('svg2png.sh'), $dir );
    is( $r->{status}, 0, 'svg2png succeeds' ) or diag( $r->{stderr} );
    ok( -f "$dir/a.png", 'png created' );

    my $r2 = run( $sh, script('svg2png.sh'), $dir );
    is( $r2->{status}, 0, 'second run succeeds' );
    like( $r2->{stdout}, qr/Skipping \(already exists\)/sm,
        'existing skipped' );
}

# svg2png: names with spaces are handled
{
    my $bin = mkstubs( 'rsvg-convert' => $rsvg_ok );
    my $dir = tempdir( CLEANUP => 1 );
    spew( "$dir/my icon.svg", "<svg xmlns='http://www.w3.org/2000/svg'/>\n" );
    local $ENV{PATH} = "$bin:" . ( $ENV{PATH} // q{} );
    my $r = run( $sh, script('svg2png.sh'), $dir );
    is( $r->{status}, 0, 'spaces handled' );
    ok( -f "$dir/my icon.png", 'png created for spaced name' );
}

# svg2png: missing directory fails
{
    my $bin = mkstubs( 'rsvg-convert' => $rsvg_ok );
    local $ENV{PATH} = "$bin:" . ( $ENV{PATH} // q{} );
    my $r = run( $sh, script('svg2png.sh'), '/no/such/dir/exists' );
    isnt( $r->{status}, 0, 'missing directory fails' );
}

# svg2png: missing dependency (empty PATH)
{
    my $empty = tempdir( CLEANUP => 1 );
    my $dir   = tempdir( CLEANUP => 1 );
    spew( "$dir/a.svg", "<svg xmlns='http://www.w3.org/2000/svg'/>\n" );
    local $ENV{PATH} = $empty;
    my $r = run( $sh, script('svg2png.sh'), $dir );
    isnt( $r->{status}, 0, 'missing rsvg-convert fails' );
    like( $r->{stderr}, qr/is not installed/sm, 'message' );
}

done_testing();
