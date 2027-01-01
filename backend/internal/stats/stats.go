package stats

import (
	"sort"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

const (
	topListLimit = 20
	recentDays   = 30
)

type TrackStat struct {
	TrackKey     string    `json:"trackKey"`
	Title        string    `json:"title"`
	Artist       string    `json:"artist"`
	Album        string    `json:"album"`
	Source       string    `json:"source"`
	ListenedMs   int64     `json:"listenedMs"`
	PlayCount    int       `json:"playCount"`
	LastPlayedAt time.Time `json:"lastPlayedAt"`
}

type ArtistStat struct {
	Artist     string `json:"artist"`
	ListenedMs int64  `json:"listenedMs"`
	PlayCount  int    `json:"playCount"`
	TrackCount int    `json:"trackCount"`
}

type HourStat struct {
	Hour       int   `json:"hour"`
	ListenedMs int64 `json:"listenedMs"`
	PlayCount  int   `json:"playCount"`
}

type PlatformStat struct {
	Source     string `json:"source"`
	ListenedMs int64  `json:"listenedMs"`
	PlayCount  int    `json:"playCount"`
}

type DayStat struct {
	Date       string `json:"date"`
	ListenedMs int64  `json:"listenedMs"`
	PlayCount  int    `json:"playCount"`
}

type WeeklyRecap struct {
	StartDate       string      `json:"startDate"`
	EndDate         string      `json:"endDate"`
	TotalDurationMs int64       `json:"totalDurationMs"`
	PlayCount       int         `json:"playCount"`
	ActiveDays      int         `json:"activeDays"`
	TopTrack        *TrackStat  `json:"topTrack,omitempty"`
	TopArtist       *ArtistStat `json:"topArtist,omitempty"`
	Days            []DayStat   `json:"days"`
}

type Overview struct {
	TotalDurationMs int64          `json:"totalDurationMs"`
	TotalPlays      int            `json:"totalPlays"`
	TrackCount      int            `json:"trackCount"`
	ArtistCount     int            `json:"artistCount"`
	ActiveDays      int            `json:"activeDays"`
	CurrentStreak   int            `json:"currentStreak"`
	LongestStreak   int            `json:"longestStreak"`
	TodayDurationMs int64          `json:"todayDurationMs"`
	TopTracks       []TrackStat    `json:"topTracks"`
	TopArtists      []ArtistStat   `json:"topArtists"`
	Hours           []HourStat     `json:"hours"`
	Platforms       []PlatformStat `json:"platforms"`
	Weekly          WeeklyRecap    `json:"weekly"`
	Daily           []DayStat      `json:"daily"`
}

type TrackDetail struct {
	TrackKey        string     `json:"trackKey"`
	Title           string     `json:"title"`
	Artist          string     `json:"artist"`
	Album           string     `json:"album"`
	Source          string     `json:"source"`
	TotalDurationMs int64      `json:"totalDurationMs"`
	PlayCount       int        `json:"playCount"`
	FirstPlayedAt   time.Time  `json:"firstPlayedAt"`
	LastPlayedAt    time.Time  `json:"lastPlayedAt"`
	Daily           []DayStat  `json:"daily"`
	Hours           []HourStat `json:"hours"`
}

func offsetLocation(offsetMinutes int) *time.Location {
	if offsetMinutes < -14*60 {
		offsetMinutes = -14 * 60
	}
	if offsetMinutes > 14*60 {
		offsetMinutes = 14 * 60
	}
	return time.FixedZone("local", offsetMinutes*60)
}

func validEvents(events []storage.PlayEvent) []storage.PlayEvent {
	result := make([]storage.PlayEvent, 0, len(events))
	for _, event := range events {
		if event.ListenedMs > 0 && strings.TrimSpace(event.TrackKey) != "" {
			result = append(result, event)
		}
	}
	return result
}

func sourceOf(event storage.PlayEvent) string {
	source := strings.TrimSpace(event.Source)
	if source == "" {
		return "local"
	}
	return source
}

func artistOf(event storage.PlayEvent) string {
	artist := strings.TrimSpace(event.Artist)
	if artist == "" {
		return "未知歌手"
	}
	return artist
}

func titleOf(event storage.PlayEvent) string {
	title := strings.TrimSpace(event.Title)
	if title == "" {
		return "未知歌曲"
	}
	return title
}

func trackMap(events []storage.PlayEvent) map[string]*TrackStat {
	result := make(map[string]*TrackStat)
	for _, event := range events {
		key := strings.TrimSpace(event.TrackKey)
		stat := result[key]
		if stat == nil {
			stat = &TrackStat{TrackKey: key}
			result[key] = stat
		}
		stat.ListenedMs += event.ListenedMs
		stat.PlayCount++
		if event.PlayedAt.After(stat.LastPlayedAt) {
			stat.LastPlayedAt = event.PlayedAt
			stat.Title = titleOf(event)
			stat.Artist = artistOf(event)
			stat.Album = strings.TrimSpace(event.Album)
			stat.Source = sourceOf(event)
		} else if stat.Title == "" {
			stat.Title = titleOf(event)
			stat.Artist = artistOf(event)
			stat.Album = strings.TrimSpace(event.Album)
			stat.Source = sourceOf(event)
		}
	}
	return result
}

func sortedTracks(tracks map[string]*TrackStat) []TrackStat {
	list := make([]TrackStat, 0, len(tracks))
	for _, stat := range tracks {
		list = append(list, *stat)
	}
	sort.SliceStable(list, func(i, j int) bool {
		if list[i].ListenedMs != list[j].ListenedMs {
			return list[i].ListenedMs > list[j].ListenedMs
		}
		if list[i].PlayCount != list[j].PlayCount {
			return list[i].PlayCount > list[j].PlayCount
		}
		return list[i].TrackKey < list[j].TrackKey
	})
	return list
}

type artistAccumulator struct {
	stat   ArtistStat
	tracks map[string]struct{}
}

func artistStats(events []storage.PlayEvent) []ArtistStat {
	accumulators := make(map[string]*artistAccumulator)
	for _, event := range events {
		name := artistOf(event)
		acc := accumulators[name]
		if acc == nil {
			acc = &artistAccumulator{
				stat:   ArtistStat{Artist: name},
				tracks: make(map[string]struct{}),
			}
			accumulators[name] = acc
		}
		acc.stat.ListenedMs += event.ListenedMs
		acc.stat.PlayCount++
		acc.tracks[strings.TrimSpace(event.TrackKey)] = struct{}{}
	}
	result := make([]ArtistStat, 0, len(accumulators))
	for _, acc := range accumulators {
		acc.stat.TrackCount = len(acc.tracks)
		result = append(result, acc.stat)
	}
	sort.SliceStable(result, func(i, j int) bool {
		if result[i].ListenedMs != result[j].ListenedMs {
			return result[i].ListenedMs > result[j].ListenedMs
		}
		if result[i].PlayCount != result[j].PlayCount {
			return result[i].PlayCount > result[j].PlayCount
		}
		return result[i].Artist < result[j].Artist
	})
	return result
}

func limitTracks(list []TrackStat) []TrackStat {
	if len(list) > topListLimit {
		return list[:topListLimit]
	}
	return list
}

func limitArtists(list []ArtistStat) []ArtistStat {
	if len(list) > topListLimit {
		return list[:topListLimit]
	}
	return list
}

func emptyHours() []HourStat {
	hours := make([]HourStat, 24)
	for i := range hours {
		hours[i].Hour = i
	}
	return hours
}

func hourStats(events []storage.PlayEvent, loc *time.Location) []HourStat {
	hours := emptyHours()
	for _, event := range events {
		hour := event.PlayedAt.In(loc).Hour()
		hours[hour].ListenedMs += event.ListenedMs
		hours[hour].PlayCount++
	}
	return hours
}

func emptyRecentDays(today time.Time) []DayStat {
	days := make([]DayStat, recentDays)
	start := today.AddDate(0, 0, -(recentDays - 1))
	for i := range days {
		days[i].Date = start.AddDate(0, 0, i).Format("2006-01-02")
	}
	return days
}

func fillDayStats(events []storage.PlayEvent, loc *time.Location, days []DayStat) {
	byDate := make(map[string]int, len(days))
	for i := range days {
		byDate[days[i].Date] = i
	}
	for _, event := range events {
		date := event.PlayedAt.In(loc).Format("2006-01-02")
		if index, ok := byDate[date]; ok {
			days[index].ListenedMs += event.ListenedMs
			days[index].PlayCount++
		}
	}
}

func ComputeOverview(events []storage.PlayEvent, now time.Time, tzOffsetMinutes int) Overview {
	loc := offsetLocation(tzOffsetMinutes)
	valid := validEvents(events)
	localNow := now.In(loc)
	today := time.Date(localNow.Year(), localNow.Month(), localNow.Day(), 0, 0, 0, 0, loc)

	tracks := trackMap(valid)
	topTracks := limitTracks(sortedTracks(tracks))
	artists := artistStats(valid)
	topArtists := limitArtists(artists)

	activeDates := make(map[string]struct{})
	daysByDate := make(map[string]*DayStat)
	var totalDuration int64
	var todayDuration int64
	for _, event := range valid {
		local := event.PlayedAt.In(loc)
		date := local.Format("2006-01-02")
		activeDates[date] = struct{}{}
		totalDuration += event.ListenedMs
		if date == today.Format("2006-01-02") {
			todayDuration += event.ListenedMs
		}
		day := daysByDate[date]
		if day == nil {
			day = &DayStat{Date: date}
			daysByDate[date] = day
		}
		day.ListenedMs += event.ListenedMs
		day.PlayCount++
	}

	currentStreak := 0
	cursor := today
	if _, ok := activeDates[cursor.Format("2006-01-02")]; !ok {
		cursor = cursor.AddDate(0, 0, -1)
	}
	for {
		if _, ok := activeDates[cursor.Format("2006-01-02")]; !ok {
			break
		}
		currentStreak++
		cursor = cursor.AddDate(0, 0, -1)
	}

	dates := make([]string, 0, len(activeDates))
	for date := range activeDates {
		dates = append(dates, date)
	}
	sort.Strings(dates)
	longestStreak := 0
	streak := 0
	var previous time.Time
	for index, date := range dates {
		parsed, err := time.ParseInLocation("2006-01-02", date, loc)
		if err != nil {
			continue
		}
		if index > 0 && parsed.Sub(previous) == 24*time.Hour {
			streak++
		} else {
			streak = 1
		}
		if streak > longestStreak {
			longestStreak = streak
		}
		previous = parsed
	}

	// Weekly recap uses Monday as the first day of the week.
	daysSinceMonday := (int(today.Weekday()) + 6) % 7
	monday := today.AddDate(0, 0, -daysSinceMonday)
	weeklyDays := make([]DayStat, 7)
	for i := range weeklyDays {
		weeklyDays[i].Date = monday.AddDate(0, 0, i).Format("2006-01-02")
	}
	weekStart := monday.Format("2006-01-02")
	weekEnd := monday.AddDate(0, 0, 6).Format("2006-01-02")
	weekEvents := make([]storage.PlayEvent, 0)
	for _, event := range valid {
		date := event.PlayedAt.In(loc).Format("2006-01-02")
		if date < weekStart || date > weekEnd {
			continue
		}
		weekEvents = append(weekEvents, event)
	}
	fillDayStats(weekEvents, loc, weeklyDays)
	var weekDuration int64
	weekActiveDays := 0
	for _, day := range weeklyDays {
		weekDuration += day.ListenedMs
		if day.PlayCount > 0 {
			weekActiveDays++
		}
	}
	weekly := WeeklyRecap{
		StartDate:       weekStart,
		EndDate:         weekEnd,
		TotalDurationMs: weekDuration,
		PlayCount:       len(weekEvents),
		ActiveDays:      weekActiveDays,
		Days:            weeklyDays,
	}
	if len(weekEvents) > 0 {
		weekTracks := limitTracks(sortedTracks(trackMap(weekEvents)))
		weekArtists := limitArtists(artistStats(weekEvents))
		if len(weekTracks) > 0 {
			top := weekTracks[0]
			weekly.TopTrack = &top
		}
		if len(weekArtists) > 0 {
			top := weekArtists[0]
			weekly.TopArtist = &top
		}
	}

	platformMap := make(map[string]*PlatformStat)
	for _, event := range valid {
		source := sourceOf(event)
		stat := platformMap[source]
		if stat == nil {
			stat = &PlatformStat{Source: source}
			platformMap[source] = stat
		}
		stat.ListenedMs += event.ListenedMs
		stat.PlayCount++
	}
	platforms := make([]PlatformStat, 0, len(platformMap))
	for _, stat := range platformMap {
		platforms = append(platforms, *stat)
	}
	sort.SliceStable(platforms, func(i, j int) bool {
		if platforms[i].ListenedMs != platforms[j].ListenedMs {
			return platforms[i].ListenedMs > platforms[j].ListenedMs
		}
		return platforms[i].Source < platforms[j].Source
	})

	daily := emptyRecentDays(today)
	fillDayStats(valid, loc, daily)

	return Overview{
		TotalDurationMs: totalDuration,
		TotalPlays:      len(valid),
		TrackCount:      len(tracks),
		ArtistCount:     len(artists),
		ActiveDays:      len(activeDates),
		CurrentStreak:   currentStreak,
		LongestStreak:   longestStreak,
		TodayDurationMs: todayDuration,
		TopTracks:       topTracks,
		TopArtists:      topArtists,
		Hours:           hourStats(valid, loc),
		Platforms:       platforms,
		Weekly:          weekly,
		Daily:           daily,
	}
}

func ComputeTrack(events []storage.PlayEvent, trackKey string, now time.Time, tzOffsetMinutes int) TrackDetail {
	loc := offsetLocation(tzOffsetMinutes)
	localNow := now.In(loc)
	today := time.Date(localNow.Year(), localNow.Month(), localNow.Day(), 0, 0, 0, 0, loc)
	detail := TrackDetail{
		TrackKey: strings.TrimSpace(trackKey),
		Daily:    emptyRecentDays(today),
		Hours:    emptyHours(),
	}
	filtered := make([]storage.PlayEvent, 0)
	for _, event := range validEvents(events) {
		if strings.TrimSpace(event.TrackKey) == detail.TrackKey {
			filtered = append(filtered, event)
		}
	}
	if len(filtered) == 0 {
		return detail
	}
	for _, event := range filtered {
		detail.TotalDurationMs += event.ListenedMs
		detail.PlayCount++
		if detail.FirstPlayedAt.IsZero() || event.PlayedAt.Before(detail.FirstPlayedAt) {
			detail.FirstPlayedAt = event.PlayedAt
		}
		if event.PlayedAt.After(detail.LastPlayedAt) {
			detail.LastPlayedAt = event.PlayedAt
			detail.Title = titleOf(event)
			detail.Artist = artistOf(event)
			detail.Album = strings.TrimSpace(event.Album)
			detail.Source = sourceOf(event)
		}
	}
	detail.Hours = hourStats(filtered, loc)
	fillDayStats(filtered, loc, detail.Daily)
	return detail
}
