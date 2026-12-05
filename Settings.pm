package Plugins::DeezerNewReleases::Settings;
use strict;
use warnings;
use base qw(Slim::Web::Settings);
use Slim::Utils::Prefs;
use Slim::Utils::Strings qw(string);
use Plugins::DeezerNewReleases::Core;
my $prefs = preferences('plugin.deezernewreleases');
sub name { Slim::Web::HTTP::CSRF->protectName('PLUGIN_DEEZERNEWRELEASES') }
sub page { Slim::Web::HTTP::CSRF->protectURI('plugins/DeezerNewReleases/settings.html') }
sub handler {
    my ($class,$client,$params) = @_;
    if ($params->{saveSettings}) {
        my %map = %{ $prefs->get('mappings') || {} };
        for my $key (keys %$params) {
            next unless $key =~ /^mapping_(\d+)$/;
            my $id = $1;
            my $value = $params->{$key} // '';
            $value =~ s/^\s+|\s+$//g;
            if ($value eq '') { delete $map{$id}; }
            elsif ($value =~ /^\d+$/) { $map{$id} = $value; }
            else { $params->{warning} = string('PLUGIN_DNR_INVALID_MAPPING'); }
        }
        $prefs->set('mappings', \%map);
    }
    Plugins::DeezerNewReleases::Plugin::start_refresh() if $params->{refresh};
    return $class->SUPER::handler($client,$params);
}
sub beforeRender {
    my ($class,$params) = @_;
    my $artists = $prefs->get('artists') || {};
    my $map = $prefs->get('mappings') || {};
    $params->{artists} = [ map {
        my $id = $_;
        my $info = $artists->{$id};
        my @candidates = grep { ref($_) eq 'HASH' && defined($_->{id}) && $_->{id} =~ /^[1-9]\d*$/ && defined($_->{name}) && length($_->{name}) } @{ $info->{candidates} || [] };
        splice @candidates, 5 if @candidates > 5;
        my @visible = map { +{ %$_, different => Plugins::DeezerNewReleases::Core::normalize($_->{name}) ne Plugins::DeezerNewReleases::Core::normalize($info->{name}) } } @candidates;
        +{ id => $id, name => $info->{name}, status => $info->{status}, deezer_id => $info->{deezer_id}, candidates => \@visible, mapping => $map->{$id} }
    } sort { lc($artists->{$a}{name}) cmp lc($artists->{$b}{name}) } keys %$artists ];
}
1;
