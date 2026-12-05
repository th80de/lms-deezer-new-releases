package Plugins::DeezerNewReleases::Plugin;
use strict;
use warnings;
use utf8;
use base qw(Slim::Plugin::OPMLBased);
use Slim::Utils::Prefs;
use Slim::Utils::Timers;
use Slim::Utils::Log;
use Slim::Utils::Strings qw(cstring);
use Slim::Utils::PluginManager;
use Slim::Networking::SimpleAsyncHTTP;
use Slim::Schema;
use JSON::PP qw(decode_json);
use URI::Escape qw(uri_escape_utf8);
use Plugins::DeezerNewReleases::Core;

my $prefs = preferences('plugin.deezernewreleases');
my $log = logger('plugin.deezernewreleases');
my $running;
my $generation = 0;
my $WEEK = 7 * 86400;

sub initPlugin {
    my $class = shift;
    $prefs->init({ mappings => {}, results => {}, artists => {}, last_attempt => 0, last_success => 0 });
    $class->SUPER::initPlugin(feed => \&feed, tag => 'deezernewreleases', menu => 'apps', is_app => 1);
    if (main::WEBUI) { require Plugins::DeezerNewReleases::Settings; Plugins::DeezerNewReleases::Settings->new(); }
    Slim::Utils::Timers::setTimer($class, time() + 10, \&schedule);
}
sub shutdownPlugin {
    my $class = shift;
    $generation++;
    $running = 0;
    Slim::Utils::Timers::killTimers($class);
    $class->SUPER::shutdownPlugin(@_);
}
sub getDisplayName { 'PLUGIN_DEEZERNEWRELEASES' }
sub schedule {
    my ($class) = @_;
    start_refresh() if !$running && time() - ($prefs->get('last_attempt') || 0) >= $WEEK;
    Slim::Utils::Timers::setTimer($class, time() + 3600, \&schedule);
}
sub local_artists {
    my $dbh = Slim::Schema->storage->dbh;
    # contributor_track proves the role belongs to an actual local audio file.
    my $sql = q{SELECT DISTINCT c.id, c.name FROM contributors c JOIN contributor_track ct ON ct.contributor = c.id JOIN tracks t ON t.id = ct.track WHERE ct.role = 5 AND t.remote = 0 AND t.audio = 1 AND c.name IS NOT NULL AND c.name <> ''};
    my $rows = $dbh->selectall_arrayref($sql, { Slice => {} });
    my $various_id = eval { Slim::Schema->variousArtistsObject->id };
    return [ grep { (!defined($various_id) || $_->{id} != $various_id) && Plugins::DeezerNewReleases::Core::normalize($_->{name}) ne 'various artists' && Plugins::DeezerNewReleases::Core::normalize($_->{name}) ne 'various' } @$rows ];
}
sub start_refresh {
    return 0 if $running;
    my $artists = eval { local_artists() };
    if ($@ || !$artists) {
        $prefs->set('last_attempt', time());
        $prefs->set('status', 'library_error');
        $log->warn("Could not read local album artists: $@");
        return 0;
    }
    $running = 1;
    my $run = ++$generation;
    $prefs->set('last_attempt', time());
    $prefs->set('status', 'running');
    my $old = $prefs->get('results') || {};
    my $previous_artists = $prefs->get('artists') || {};
    my %live = map { $_->{id} => 1 } @$artists;
    my %results = map { $_ => $old->{$_} } grep { $live{$_} } keys %$old;
    my %artist_info;
    my $errors = 0;
    my @queue = @$artists;
    my $next;
    $next = sub {
        return if $run != $generation;
        my $artist = shift @queue;
        if (!$artist) {
            $prefs->set('results', \%results);
            $prefs->set('artists', \%artist_info);
            $prefs->set('last_success', time()) unless $errors;
            $prefs->set('status', $errors ? 'partial' : 'ok');
            $running = 0;
            $next = undef;
            return;
        }
        my ($id,$name) = @$artist{qw(id name)};
        $artist_info{$id} = { name => $name };
        if (($previous_artists->{$id}{name} // '') eq $name && ref($previous_artists->{$id}{candidates}) eq 'ARRAY') {
            $artist_info{$id}{candidates} = $previous_artists->{$id}{candidates};
        }
        my $mapping = ($prefs->get('mappings') || {})->{$id};
        if (defined $mapping && $mapping eq '0') {
            delete $results{$id};
            $artist_info{$id}{status} = 'excluded';
            return $next->();
        }
        my $fetch_albums = sub {
            my ($deezer_id) = @_;
            _pages('/artist/' . $deezer_id . '/albums', sub {
                my ($items, $error) = @_;
                return if $run != $generation;
                if ($error) { $errors++; $artist_info{$id}{status} = 'error'; }
                else {
                    $artist_info{$id}{status} = 'matched';
                    $artist_info{$id}{deezer_id} = $deezer_id;
                    $results{$id} = Plugins::DeezerNewReleases::Core::releases({ $id => [ map { +{ %$_, local_artist => $name } } @$items ] }, time());
                }
                Slim::Utils::Timers::setTimer(__PACKAGE__, time() + 0.3, $next);
            });
        };
        if (defined $mapping && $mapping =~ /^[1-9]\d*$/) { return $fetch_albums->($mapping); }
        _pages('/search/artist?q=' . uri_escape_utf8($name), sub {
            my ($items,$error) = @_;
            return if $run != $generation;
            if ($error) { $errors++; $artist_info{$id}{status} = 'error'; return Slim::Utils::Timers::setTimer(__PACKAGE__, time() + 0.3, $next); }
            my $matched = Plugins::DeezerNewReleases::Core::match_artist($name, $items);
            if (!$matched) {
                $artist_info{$id}{status} = @$items ? 'ambiguous' : 'missing';
                $artist_info{$id}{candidates} = [ map { { id => $_->{id}, name => $_->{name} } } grep { defined $_->{id} && defined $_->{name} } @$items ];
                delete $results{$id};
                return Slim::Utils::Timers::setTimer(__PACKAGE__, time() + 0.3, $next);
            }
            $fetch_albums->($matched->{id});
        });
    };
    $next->();
    return 1;
}

# Construct pagination URLs locally: never follow arbitrary URLs returned by the service.
sub _pages {
    my ($path, $done) = @_;
    my @items;
    my $offset = 0;
    my $get;
    $get = sub {
        my $separator = $path =~ /\?/ ? '&' : '?';
        my $url = 'https://api.deezer.com' . $path . $separator . 'limit=100&index=' . $offset;
        Slim::Networking::SimpleAsyncHTTP->new(sub {
            my $response = shift;
            my $data = eval { decode_json($response->content) };
            if ($@ || ref($data) ne 'HASH' || $data->{error} || ref($data->{data}) ne 'ARRAY' || grep { ref($_) ne 'HASH' } @{$data->{data} || []}) { $log->warn('Deezer returned an invalid response'); return $done->(undef, 'invalid response'); }
            push @items, @{$data->{data}};
            if ($data->{next}) {
                return $done->(undef, 'invalid pagination') if !@{$data->{data}} || $offset >= 9900;
                $offset += scalar @{$data->{data}};
                return Slim::Utils::Timers::setTimer(__PACKAGE__, time() + 0.3, $get);
            }
            $done->(\@items, undef);
        }, sub { $log->warn('Deezer request failed'); $done->(undef, 'network error'); }, { timeout => 20 })->get($url);
    };
    $get->();
}
sub feed {
    my ($client,$cb) = @_;
    my @items = ({ name => cstring($client, 'PLUGIN_DNR_REFRESH'), type => 'link', url => sub {
        my ($c,$callback) = @_;
        my $started = start_refresh();
        $callback->({items => [{type => 'text', name => cstring($c, $started ? 'PLUGIN_DNR_STARTED' : 'PLUGIN_DNR_NOT_STARTED')}]});
    }});
    if (!Slim::Utils::PluginManager->isEnabled('Plugins::Deezer::Plugin')) {
        push @items, {type => 'text', name => cstring($client, 'PLUGIN_DNR_DEEZER_MISSING')};
    } elsif (!eval { Plugins::Deezer::API->getSomeUserId() }) {
        push @items, {type => 'text', name => cstring($client, 'PLUGIN_DNR_LOGIN')};
    }
    my $status = $prefs->get('status') || 'never';
    push @items, {type => 'text', name => cstring($client, 'PLUGIN_DNR_STATUS_' . uc($status))};
    my $last = $prefs->get('last_success');
    push @items, {type => 'text', name => cstring($client, 'PLUGIN_DNR_LAST') . ': ' . scalar localtime($last)} if $last;
    my $results = $prefs->get('results') || {};
    my %by_name = map { $_ => $results->{$_} } keys %$results;
    my $releases = Plugins::DeezerNewReleases::Core::releases(\%by_name, time());
    for my $album (@$releases) {
        my $item;
        if (Slim::Utils::PluginManager->isEnabled('Plugins::Deezer::Plugin') && Plugins::Deezer::Plugin->can('renderItem')) {
            $item = eval { Plugins::Deezer::Plugin::renderItem($client, { %$album, type => 'album', artist => { name => $album->{local_artist} } }, { addArtistToTitle => 1 }) };
        }
        $item ||= { type => 'text', image => $album->{cover_medium} };
        $item->{name} = join(' — ', $album->{release_date}, $album->{local_artist}, $album->{title});
        $item->{line1} = $album->{title};
        $item->{line2} = join(' · ', grep { defined && length } ($album->{local_artist}, $album->{release_date}, $album->{record_type}));
        push @items, $item;
    }
    $cb->({ items => \@items });
}
1;
