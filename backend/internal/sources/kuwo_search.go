package sources

import (
	"encoding/json"
	"fmt"
	"net/url"
	"strconv"
	"strings"

	"github.com/guohuiyuan/music-lib/kuwo"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/utils"
)

// music-lib v1.1.2 maps Kuwo search covers from hts_MVPIC, which is the MV
// thumbnail rather than the album artwork. Keep the search request here and
// prefer the album cover fields returned by the same response until upstream
// fixes the mapping.
var kuwoSongSearchEndpoint = "https://www.kuwo.cn/search/searchMusicBykeyWord"

func kuwoSearchSongs(keyword, cookie string) ([]model.Song, error) {
	params := url.Values{}
	params.Set("vipver", "1")
	params.Set("client", "kt")
	params.Set("ft", "music")
	params.Set("cluster", "0")
	params.Set("strategy", "2012")
	params.Set("encoding", "utf8")
	params.Set("rformat", "json")
	params.Set("mobi", "1")
	params.Set("issubtitle", "1")
	params.Set("show_copyright_off", "1")
	params.Set("pn", "0")
	params.Set("rn", "10")
	params.Set("all", keyword)

	apiURL := kuwoSongSearchEndpoint + "?" + params.Encode()
	headers := []utils.RequestOption{
		utils.WithHeader("User-Agent", kuwo.UserAgent),
		utils.WithRandomIPHeader(),
	}
	if trimmed := strings.TrimSpace(cookie); trimmed != "" {
		headers = append(headers, utils.WithHeader("Cookie", trimmed))
	}
	body, err := utils.Get(apiURL, headers...)
	if err != nil {
		return nil, err
	}
	return parseKuwoSongSearch(body)
}

func parseKuwoSongSearch(body []byte) ([]model.Song, error) {
	var resp struct {
		AbsList []struct {
			MusicRID        string `json:"MUSICRID"`
			SongName        string `json:"SONGNAME"`
			Artist          string `json:"ARTIST"`
			Album           string `json:"ALBUM"`
			Duration        string `json:"DURATION"`
			MInfo           string `json:"MINFO"`
			BitSwitch       int    `json:"bitSwitch"`
			WebAlbumPic     string `json:"web_albumpic_short"`
			WebAlbumPicFull string `json:"web_albumpic"`
			Pic120          string `json:"pic120"`
			AlbumPic        string `json:"albumpic"`
		} `json:"abslist"`
	}
	if err := json.Unmarshal(body, &resp); err != nil {
		return nil, fmt.Errorf("kuwo json parse error: %w", err)
	}

	songs := make([]model.Song, 0, len(resp.AbsList))
	for _, item := range resp.AbsList {
		if item.BitSwitch == 0 {
			continue
		}
		cleanID := strings.TrimPrefix(item.MusicRID, "MUSIC_")
		duration, _ := strconv.Atoi(item.Duration)
		size, bitrate := parseKuwoMInfo(item.MInfo)
		coverRaw := firstNonEmptyString(
			item.WebAlbumPic,
			item.WebAlbumPicFull,
			item.Pic120,
			item.AlbumPic,
		)
		songs = append(songs, model.Song{
			Source:   "kuwo",
			ID:       cleanID,
			Name:     item.SongName,
			Artist:   item.Artist,
			Album:    item.Album,
			Duration: duration,
			Size:     size,
			Bitrate:  bitrate,
			Cover:    normalizeKuwoAlbumCover(coverRaw),
			Link:     fmt.Sprintf("http://www.kuwo.cn/play_detail/%s", cleanID),
			Extra: map[string]string{
				"rid": cleanID,
			},
		})
	}
	return songs, nil
}

func firstNonEmptyString(values ...string) string {
	for _, value := range values {
		if trimmed := strings.TrimSpace(value); trimmed != "" {
			return trimmed
		}
	}
	return ""
}

func normalizeKuwoAlbumCover(raw string) string {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return ""
	}
	if strings.HasPrefix(raw, "//") {
		raw = "https:" + raw
	} else if !strings.HasPrefix(raw, "http://") && !strings.HasPrefix(raw, "https://") {
		if strings.HasPrefix(raw, "img") {
			raw = "https://" + raw
		} else {
			raw = "https://img1.kuwo.cn/star/albumcover/" + strings.TrimPrefix(raw, "/")
		}
	}
	replacements := []struct {
		old string
		new string
	}{
		{"/120/", "/500/"},
		{"/150/", "/500/"},
		{"/240/", "/500/"},
		{"_100.", "_500."},
		{"_120.", "_500."},
		{"_150.", "_500."},
		{"_240.", "_500."},
	}
	for _, replacement := range replacements {
		if strings.Contains(raw, replacement.old) {
			raw = strings.Replace(raw, replacement.old, replacement.new, 1)
		}
	}
	return raw
}

func parseKuwoMInfo(minfo string) (int64, int) {
	if strings.TrimSpace(minfo) == "" {
		return 0, 128
	}
	type formatInfo struct {
		format  string
		bitrate string
		size    int64
	}
	var formats []formatInfo
	for _, part := range strings.Split(minfo, ";") {
		fields := map[string]string{}
		for _, attr := range strings.Split(part, ",") {
			pair := strings.SplitN(attr, ":", 2)
			if len(pair) == 2 {
				fields[strings.TrimSpace(pair[0])] = strings.TrimSpace(pair[1])
			}
		}
		sizeText := strings.TrimSuffix(strings.ToLower(fields["size"]), "mb")
		if sizeText == "" {
			continue
		}
		sizeMB, _ := strconv.ParseFloat(sizeText, 64)
		formats = append(formats, formatInfo{
			format:  fields["format"],
			bitrate: fields["bitrate"],
			size:    int64(sizeMB * 1024 * 1024),
		})
	}
	var size int64
	for _, candidate := range []func(formatInfo) bool{
		func(f formatInfo) bool { return f.format == "mp3" && f.bitrate == "128" },
		func(f formatInfo) bool { return f.format == "mp3" && f.bitrate == "320" },
		func(f formatInfo) bool { return f.format == "flac" && f.bitrate == "2000" },
		func(f formatInfo) bool { return f.format == "flac" },
	} {
		for _, f := range formats {
			if candidate(f) {
				size = f.size
				break
			}
		}
		if size > 0 {
			break
		}
	}
	if size == 0 {
		for _, f := range formats {
			if f.size > size {
				size = f.size
			}
		}
	}
	bitrate := 128
	for _, match := range []struct {
		ok    func(formatInfo) bool
		value int
	}{
		{func(f formatInfo) bool { return f.format == "mp3" && f.bitrate == "128" }, 128},
		{func(f formatInfo) bool { return f.format == "mp3" && f.bitrate == "320" }, 320},
		{func(f formatInfo) bool { return f.format == "flac" && f.bitrate == "2000" }, 2000},
		{func(f formatInfo) bool { return f.format == "flac" }, 800},
	} {
		found := false
		for _, f := range formats {
			if match.ok(f) {
				bitrate = match.value
				found = true
				break
			}
		}
		if found {
			break
		}
	}
	return size, bitrate
}
