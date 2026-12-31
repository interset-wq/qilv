package playlist

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestLocalPlaylistAdaptersAndService(t *testing.T) {
	ctx := context.Background()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: "/music/a.flac", Title: "第一篇", Artist: "歌手", Album: "专辑",
		Format: "flac", Size: 1024, Duration: 180,
	}); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: "/music/b.mp3", Title: "第二篇", Artist: "歌手", Album: "专辑",
		Format: "mp3", Size: 512, Duration: 90,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ToggleFavorite(ctx, "/music/a.flac"); err != nil {
		t.Fatal(err)
	}
	local, err := store.CreatePlaylist(ctx, "夜行")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, local.ID, []string{"/music/a.flac", "/music/b.mp3"}); err != nil {
		t.Fatal(err)
	}

	lists, err := store.Playlists(ctx)
	if err != nil || len(lists) != 1 {
		t.Fatalf("playlists = %+v, err = %v", lists, err)
	}
	descriptor := LocalPlaylist(lists[0], nil)
	if descriptor.ID != "local:"+formatID(local.ID) || descriptor.Kind != KindLocal ||
		descriptor.Loaded || descriptor.TrackCount != 2 || descriptor.Title != "夜行" {
		t.Fatalf("descriptor = %+v", descriptor)
	}
	if !descriptor.Capabilities.CanEdit || !descriptor.Capabilities.Persistent {
		t.Fatalf("local capabilities = %+v", descriptor.Capabilities)
	}
	if descriptor.Items != nil {
		t.Fatalf("unloaded descriptor items = %#v", descriptor.Items)
	}

	service := NewService(store)
	resolved, err := service.Local(ctx, local.ID)
	if err != nil {
		t.Fatalf("Local error = %v", err)
	}
	if !resolved.Loaded || len(resolved.Items) != 2 {
		t.Fatalf("resolved = %+v", resolved)
	}
	if resolved.Items[1].Position != 1 || resolved.Items[1].Track.Path != "/music/b.mp3" ||
		resolved.Items[1].Track.Key != "local:/music/b.mp3" ||
		resolved.Items[1].Track.Kind != "local" {
		t.Fatalf("resolved item = %+v", resolved.Items[1])
	}

	catalog, err := service.Catalog(ctx)
	if err != nil {
		t.Fatalf("Catalog error = %v", err)
	}
	kinds := map[Kind]int{}
	for _, item := range catalog {
		kinds[item.Kind]++
	}
	for _, kind := range []Kind{KindLocal, KindFavorites, KindRecent, KindAllTracks} {
		if kinds[kind] == 0 {
			t.Fatalf("catalog missing %s: %+v", kind, catalog)
		}
	}
	favorites, err := service.FavoritesPlaylist(ctx)
	if err != nil || favorites.TrackCount != 1 || !favorites.Loaded ||
		favorites.Items[0].Track.Title != "第一篇" || !favorites.Items[0].Track.Favorite {
		t.Fatalf("favorites = %+v, err = %v", favorites, err)
	}
	if _, err := service.Local(ctx, local.ID+99); !errors.Is(err, sql.ErrNoRows) {
		t.Fatalf("missing local error = %v", err)
	}
}

func TestRemoteAdaptersPreserveMetadataAndReferences(t *testing.T) {
	remote := model.Playlist{
		ID: "p1", Name: "海岸", Source: "netease", Cover: "https://cover.test/p.jpg",
		TrackCount: 12, PlayCount: 800, Creator: "栖岸", Description: "晚风",
		Link:  "https://music.163.com/playlist?id=p1",
		Extra: map[string]string{"specialid": "42"},
	}
	adapted := RemotePlaylist(remote, "", false)
	if adapted.ID != "netease:remotePlaylist:p1" || adapted.Kind != KindRemotePlaylist ||
		adapted.TrackCount != 12 || adapted.PlayCount != 800 ||
		adapted.Creator != "栖岸" || adapted.Description != "晚风" ||
		adapted.Extra["specialid"] != "42" || adapted.Loaded {
		t.Fatalf("adapted playlist = %+v", adapted)
	}
	if !adapted.SourceRef.HasCollection() {
		t.Fatalf("source ref = %+v", adapted.SourceRef)
	}
	if adapted.SourceRef.SourceID != "netease" || adapted.SourceRef.CollectionID != "p1" ||
		adapted.SourceRef.Album {
		t.Fatalf("source ref = %+v", adapted.SourceRef)
	}
	if !adapted.Capabilities.CanImport || !adapted.Capabilities.CanDownload ||
		!adapted.Capabilities.CanRefresh {
		t.Fatalf("remote capabilities = %+v", adapted.Capabilities)
	}
	album := RemotePlaylist(remote, "", true)
	if album.Kind != KindAlbum || !album.SourceRef.Album || album.ID != "netease:album:p1" {
		t.Fatalf("album adapter = %+v", album)
	}

	chart := TopList(model.TopList{
		ID: "top1", Name: "飙升榜", Source: "qq", UpdateFrequency: "每日更新",
		TrackCount: 50, PlayCount: 9000, Extra: map[string]string{"group": "官方"},
	}, "")
	if chart.Kind != KindChart || chart.UpdateFrequency != "每日更新" ||
		chart.PlayCount != 9000 || chart.Extra["group"] != "官方" ||
		chart.SourceRef.CollectionID != "top1" {
		t.Fatalf("chart adapter = %+v", chart)
	}

	song := RemoteTrack(model.Song{
		ID: "s1", Name: "歌曲", Artist: "歌手", Album: "专辑", Source: "kugou",
		Duration: 200, Bitrate: 320, Ext: "flac", Cover: "https://cover.test/s.jpg",
		IsVIP: true, Extra: map[string]string{"hash": "h1"},
	})
	if song.Key != "remote:kugou:s1" || song.Kind != "remote" || song.Source != "kugou" ||
		song.RemoteID != "s1" || !song.IsVIP || song.AlbumID != "" ||
		song.Extra["hash"] != "h1" {
		t.Fatalf("remote track = %+v", song)
	}

	artist := Artist("  测试 歌手 ")
	if artist.Kind != KindArtist || artist.Title != "测试 歌手" ||
		artist.ID != "artist:测试-歌手" || artist.SourceRef.Query != "测试 歌手" {
		t.Fatalf("artist = %+v", artist)
	}
	albumPage := AlbumPage("测试 专辑")
	if albumPage.Kind != KindAlbum || !albumPage.SourceRef.Album ||
		albumPage.SourceRef.Query != "测试 专辑" {
		t.Fatalf("album page = %+v", albumPage)
	}
	search := Search("周杰伦", []string{"netease", "", "qq"})
	if search.Kind != KindSearch || len(search.SourceRef.SourceIDs) != 2 ||
		search.SourceRef.SourceIDs[1] != "qq" {
		t.Fatalf("search = %+v", search)
	}
}
