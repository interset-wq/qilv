package sources

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func withKuwoSearchEndpoint(t *testing.T, endpoint string) {
	t.Helper()
	previous := kuwoSongSearchEndpoint
	kuwoSongSearchEndpoint = endpoint
	t.Cleanup(func() { kuwoSongSearchEndpoint = previous })
}

func TestKuwoSearchUsesAlbumCoverInsteadOfMVThumbnail(t *testing.T) {
	var gotPath, gotQuery, gotCookie string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotPath = r.URL.Path
		gotQuery = r.URL.RawQuery
		gotCookie = r.Header.Get("Cookie")
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{
			"abslist": [
				{
					"MUSICRID": "MUSIC_4890172",
					"SONGNAME": "夜空中最亮的星",
					"ARTIST": "逃跑计划",
					"ALBUM": "世界",
					"DURATION": "252",
					"MINFO": "level:ff,bitrate:2000,format:flac,size:30.64Mb;level:p,bitrate:192,format:ogg,size:6.2Mb",
					"bitSwitch": 81920,
					"hts_MVPIC": "https://img3.kuwo.cn/wmvpic/324/12/8/796845778.jpg",
					"web_albumpic_short": "120/s4s89/75/1258931703.jpg"
				},
				{
					"MUSICRID": "MUSIC_2",
					"SONGNAME": "没有专辑封面的歌",
					"ARTIST": "歌手",
					"ALBUM": "专辑",
					"DURATION": "180",
					"MINFO": "level:p,bitrate:128,format:mp3,size:2.5Mb",
					"bitSwitch": 1,
					"hts_MVPIC": "https://img3.kuwo.cn/wmvpic/324/2/8/111.jpg"
				},
				{
					"MUSICRID": "MUSIC_3",
					"SONGNAME": "下架歌曲",
					"bitSwitch": 0
				}
			]
		}`))
	}))
	defer server.Close()
	withKuwoSearchEndpoint(t, server.URL+"/search/searchMusicBykeyWord")

	var adapter kuwoAdapter
	songs, err := adapter.Search("夜空中最亮的星", "KW_TOKEN=test")
	if err != nil {
		t.Fatalf("search failed: %v", err)
	}
	if len(songs) != 2 {
		t.Fatalf("songs = %#v", songs)
	}
	first := songs[0]
	if first.ID != "4890172" || first.Name != "夜空中最亮的星" ||
		first.Artist != "逃跑计划" || first.Album != "世界" ||
		first.Duration != 252 || first.Bitrate != 2000 || first.Size <= 0 {
		t.Fatalf("song = %#v", first)
	}
	const wantCover = "https://img1.kuwo.cn/star/albumcover/500/s4s89/75/1258931703.jpg"
	if first.Cover != wantCover {
		t.Fatalf("cover = %q, want %q", first.Cover, wantCover)
	}
	if songs[1].Cover != "" {
		t.Fatalf("missing album cover must stay empty, got %q", songs[1].Cover)
	}
	for _, song := range songs {
		if strings.Contains(song.Cover, "wmvpic") {
			t.Fatalf("MV thumbnail leaked into cover: %q", song.Cover)
		}
	}
	if gotPath != "/search/searchMusicBykeyWord" {
		t.Fatalf("path = %q", gotPath)
	}
	if !strings.Contains(gotQuery, "all=%E5%A4%9C%E7%A9%BA%E4%B8%AD%E6%9C%80%E4%BA%AE%E7%9A%84%E6%98%9F") ||
		!strings.Contains(gotQuery, "rformat=json") {
		t.Fatalf("query = %q", gotQuery)
	}
	if gotCookie != "KW_TOKEN=test" {
		t.Fatalf("cookie = %q", gotCookie)
	}
}

func TestNormalizeKuwoAlbumCoverVariants(t *testing.T) {
	cases := map[string]string{
		"120/s4s89/75/cover.jpg":                         "https://img1.kuwo.cn/star/albumcover/500/s4s89/75/cover.jpg",
		"//img3.kuwo.cn/star/albumcover/120/a.jpg":       "https://img3.kuwo.cn/star/albumcover/500/a.jpg",
		"https://img4.kuwo.cn/star/albumcover/240/a.jpg": "https://img4.kuwo.cn/star/albumcover/500/a.jpg",
		"": "",
	}
	for input, want := range cases {
		if got := normalizeKuwoAlbumCover(input); got != want {
			t.Fatalf("normalizeKuwoAlbumCover(%q) = %q, want %q", input, got, want)
		}
	}
}
