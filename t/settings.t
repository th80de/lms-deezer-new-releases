use strict;
use warnings;
use utf8;
use Test::More;
our %prefs;
BEGIN {
    for my $module (qw(Slim/Web/Settings.pm Slim/Utils/Prefs.pm Slim/Utils/Strings.pm Plugins/DeezerNewReleases/Core.pm)) { $INC{$module} = __FILE__; }
    package Slim::Web::Settings; sub handler { 'ok' }
    package Slim::Utils::Prefs; sub import { no strict 'refs'; *{caller().'::preferences'} = sub { bless {}, 'TestPrefs' } }
    package TestPrefs; sub get { $main::prefs{$_[1]} } sub set { $main::prefs{$_[1]}=$_[2] }
    package Slim::Utils::Strings; sub import { no strict 'refs'; *{caller().'::string'} = sub { $_[0] } }
}
require './Core.pm';
require './Settings.pm';
$prefs{artists}={ 1 => {name=>'The Band',status=>'ambiguous',candidates=>[map {{id=>$_, name=>$_ == 1 ? 'the  BAND' : "Other $_"}} 1..8]}, 2=>{name=>'Missing',status=>'missing'} };
$prefs{mappings}={1=>2};
my $params={};
Plugins::DeezerNewReleases::Settings->beforeRender($params);
my ($artist) = grep { $_->{id} == 1 } @{$params->{artists}};
is(scalar @{$artist->{candidates}}, 5, 'shows at most five suggestions');
is_deeply([map { $_->{id} } @{$artist->{candidates}}], [1..5], 'preserves Deezer order');
ok(!$artist->{candidates}[0]{different}, 'case and whitespace do not count as name differences');
ok($artist->{candidates}[1]{different}, 'different name is marked');
is($artist->{mapping}, 2, 'existing mapping remains visible');
my $save={saveSettings=>1,mapping_1=>3};
Plugins::DeezerNewReleases::Settings->handler(undef,$save);
is($prefs{mappings}{1},3,'entered ID is persisted through normal save');
done_testing;
