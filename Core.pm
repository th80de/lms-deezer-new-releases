package Plugins::DeezerNewReleases::Core;
use strict;
use warnings;
use utf8;
use Unicode::Normalize qw(NFKC);
use Time::Local qw(timegm);

sub normalize {
    my ($name) = @_;
    $name = lc NFKC($name // '');
    $name =~ s/^\s+|\s+$//g;
    $name =~ s/\s+/ /g;
    return $name;
}

sub match_artist {
    my ($name, $results) = @_;
    my @matches = grep { defined $_->{id} && $_->{id} =~ /^\d+$/ && normalize($_->{name}) eq normalize($name) } @$results;
    my %unique = map { $_->{id} => $_ } @matches;
    my @ids = keys %unique;
    return @ids == 1 ? $unique{$ids[0]} : undef;
}

sub cutoff {
    my ($now) = @_;
    my @d = gmtime($now);
    my ($year, $month, $day) = ($d[5] + 1899, $d[4] + 1, $d[3]);
    $day = 28 if $month == 2 && $day == 29 && ($year % 4 || ($year % 100 == 0 && $year % 400 != 0));
    return sprintf('%04d-%02d-%02d', $year, $month, $day);
}

sub valid_date {
    my ($date) = @_;
    return 0 unless defined $date && $date =~ /^(\d{4})-(\d{2})-(\d{2})$/;
    my ($y,$m,$d) = ($1,$2,$3);
    return 0 if $y < 1900 || $m < 1 || $m > 12 || $d < 1 || $d > 31;
    my $time = eval { timegm(0,0,0,$d,$m-1,$y) };
    return 0 unless defined $time;
    my @p = gmtime($time);
    return $p[5]+1900 == $y && $p[4]+1 == $m && $p[3] == $d;
}

sub releases {
    my ($by_artist, $now) = @_;
    my $cutoff = cutoff($now);
    my @today = gmtime($now);
    my $today = sprintf('%04d-%02d-%02d', $today[5]+1900, $today[4]+1, $today[3]);
    my %seen;
    my @items;
    for my $artist (sort keys %$by_artist) {
        for my $item (@{$by_artist->{$artist} || []}) {
            next unless ref($item) eq 'HASH' && defined $item->{id} && $item->{id} =~ /^\d+$/;
            next unless valid_date($item->{release_date}) && $item->{release_date} ge $cutoff && $item->{release_date} le $today;
            next unless defined $item->{title} && length $item->{title};
            next if defined($item->{record_type}) && $item->{record_type} !~ /^(?:album|ep|single)$/i;
            next if $seen{$item->{id}}++;
            push @items, { %$item, local_artist => ($item->{local_artist} // $artist) };
        }
    }
    return [ sort { $b->{release_date} cmp $a->{release_date} || lc($a->{title}) cmp lc($b->{title}) || $a->{id} <=> $b->{id} } @items ];
}
1;
