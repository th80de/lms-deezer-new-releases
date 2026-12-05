use strict;
use warnings;
use Test::More;
use JSON::PP qw(encode_json);
our (%prefs, @timers, @http, @rows);
BEGIN {
    sub main::WEBUI () { 0 }
    for my $module (qw(Slim/Plugin/OPMLBased.pm Slim/Utils/Prefs.pm Slim/Utils/Timers.pm Slim/Utils/Log.pm Slim/Utils/Strings.pm Slim/Utils/PluginManager.pm Slim/Networking/SimpleAsyncHTTP.pm Slim/Schema.pm Plugins/DeezerNewReleases/Core.pm)) { $INC{$module} = __FILE__; }
    package Slim::Plugin::OPMLBased; sub initPlugin {} sub shutdownPlugin {}
    package Slim::Utils::Prefs; sub import { no strict 'refs'; *{caller().'::preferences'} = sub { bless {}, 'TestPrefs' } }
    package TestPrefs; sub init { my ($s,$d)=@_; %main::prefs=(%$d,%main::prefs) } sub get { $main::prefs{$_[1]} } sub set { $main::prefs{$_[1]}=$_[2] }
    package Slim::Utils::Timers; sub setTimer { push @main::timers, $_[2] } sub killTimers { @main::timers=() }
    package Slim::Utils::Log; sub import { no strict 'refs'; *{caller().'::logger'} = sub { bless {}, 'TestLog' } }
    package TestLog; sub warn {}
    package Slim::Utils::Strings; sub import { no strict 'refs'; *{caller().'::cstring'} = sub { $_[1] } }
    package Slim::Utils::PluginManager; sub isEnabled { 1 }
    package Slim::Networking::SimpleAsyncHTTP; sub new { bless {ok=>$_[1], error=>$_[2]}, $_[0] } sub get { push @main::http, [$_[1],$_[0]] }
    package TestHTTP; sub content { $_[0]{content} }
    package Slim::Schema; sub storage { bless {}, 'TestStorage' }
    package TestStorage; sub dbh { bless {}, 'TestDB' }
    package TestDB; sub selectall_arrayref { return [ @main::rows ] }
    package Plugins::Deezer::API; sub getSomeUserId { 1 }
    package Plugins::Deezer::Plugin; sub renderItem { return {name => $_[1]{title}, play => 'deezer://album:' . $_[1]{id}} }
}
require './Core.pm';
require './Plugin.pm';
my $plugin = 'Plugins::DeezerNewReleases::Plugin';
$plugin->initPlugin();
@timers=();
@rows=({id=>1,name=>'The Band'}, {id=>2,name=>'Uncertain'});
ok($plugin->can('start_refresh')->(), 'refresh starts');
ok(!$plugin->can('start_refresh')->(), 'overlap prevented');
like($http[0][0], qr{/search/artist\?q=The%20Band}, 'artist search encoded');
sub respond { my ($data)=@_; my $request=shift @http; $request->[1]{ok}->(bless {content=>encode_json($data)},'TestHTTP'); }
respond({data=>[{id=>10,name=>'The Band'}]});
like($http[0][0], qr{/artist/10/albums}, 'matched artist albums requested');
my @today = gmtime(); my $recent = sprintf('%04d-%02d-%02d', $today[5]+1900, $today[4]+1, $today[3]);
respond({data=>[{id=>100,title=>'Album',release_date=>$recent}]});
(shift @timers)->();
respond({data=>[{id=>20,name=>'Uncertain'},{id=>21,name=>'Uncertain'}]});
(shift @timers)->();
is($prefs{status}, 'ok', 'refresh completed');
is($prefs{artists}{2}{status}, 'ambiguous', 'ambiguous match recorded');
is($prefs{results}{1}[0]{id}, 100, 'album stored');
my $last = $prefs{last_success};
$prefs{mappings}{2}=22;
ok($plugin->can('start_refresh')->(), 'second refresh starts');
my $req=shift @http; $req->[1]{error}->(undef,'offline');
(shift @timers)->();
like($http[0][0], qr{/artist/22/albums}, 'manual mapping used');
respond({data=>[]});
(shift @timers)->();
is($prefs{status}, 'partial', 'failure reported');
is_deeply([map { $_->{id} } @{$prefs{artists}{2}{candidates}}], [20,21], 'previous suggestions retained when a manual mapping is refreshed');
is($prefs{results}{1}[0]{id}, 100, 'previous result retained on failure');
is($prefs{last_success}, $last, 'partial refresh does not claim complete success');
$plugin->shutdownPlugin();
done_testing;
