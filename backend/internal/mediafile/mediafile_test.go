package mediafile

import (
	"bytes"
	"encoding/binary"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"os"
	"path/filepath"
	"testing"

	"github.com/bogem/id3v2/v2"
	"github.com/dhowden/tag"
)

func testCover(t *testing.T, width, height int, alpha bool) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, width, height))
	for y := 0; y < height; y++ {
		for x := 0; x < width; x++ {
			a := uint8(255)
			if alpha && (x+y)%2 == 0 {
				a = 128
			}
			img.SetNRGBA(x, y, color.NRGBA{R: 30, G: 160, B: 140, A: a})
		}
	}
	var buf bytes.Buffer
	if alpha {
		if err := png.Encode(&buf, img); err != nil {
			t.Fatal(err)
		}
	} else if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: 95}); err != nil {
		t.Fatal(err)
	}
	return buf.Bytes()
}

func TestCompressCoverResizesOpaqueToJPEG(t *testing.T) {
	cover, err := CompressCover(testCover(t, 1600, 1000, false))
	if err != nil {
		t.Fatal(err)
	}
	if cover.MimeType != "image/jpeg" {
		t.Fatalf("mime = %q", cover.MimeType)
	}
	config, err := jpeg.DecodeConfig(bytes.NewReader(cover.Data))
	if err != nil {
		t.Fatal(err)
	}
	if config.Width != CoverMaxEdge || config.Height != 500 {
		t.Fatalf("size = %dx%d", config.Width, config.Height)
	}
}

func TestCompressCoverKeepsPNGTransparency(t *testing.T) {
	cover, err := CompressCover(testCover(t, 900, 900, true))
	if err != nil {
		t.Fatal(err)
	}
	if cover.MimeType != "image/png" {
		t.Fatalf("mime = %q", cover.MimeType)
	}
	if _, err := png.DecodeConfig(bytes.NewReader(cover.Data)); err != nil {
		t.Fatal(err)
	}
}

func TestEmbedMP3WritesTextAndCoverTags(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "song.mp3")
	// Minimal MPEG frame header plus padding bytes is enough for tag writing.
	audio := append([]byte{0xff, 0xfb, 0x90, 0x64}, bytes.Repeat([]byte{0}, 256)...)
	if err := os.WriteFile(path, audio, 0o600); err != nil {
		t.Fatal(err)
	}
	cover, err := CompressCover(testCover(t, 500, 500, false))
	if err != nil {
		t.Fatal(err)
	}
	err = Embed(path, Metadata{Title: "Title", Artist: "Artist", Album: "Album"}, &cover)
	if err != nil {
		t.Fatal(err)
	}
	tagFile, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	defer tagFile.Close()
	parsed, err := tag.ReadFrom(tagFile)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Title() != "Title" || parsed.Artist() != "Artist" || parsed.Album() != "Album" {
		t.Fatalf("metadata = %q/%q/%q", parsed.Title(), parsed.Artist(), parsed.Album())
	}
	if parsed.Picture() == nil || len(parsed.Picture().Data) == 0 {
		t.Fatal("embedded cover missing")
	}
	fileTag, err := id3v2.Open(path, id3v2.Options{Parse: true})
	if err != nil {
		t.Fatal(err)
	}
	defer fileTag.Close()
	if len(fileTag.GetFrames(fileTag.CommonID("Attached picture"))) != 1 {
		t.Fatal("expected exactly one cover frame")
	}
}

func TestEmbedMP3ReplacesExistingCover(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "song.mp3")
	audio := append([]byte{0xff, 0xfb, 0x90, 0x64}, bytes.Repeat([]byte{0}, 128)...)
	if err := os.WriteFile(path, audio, 0o600); err != nil {
		t.Fatal(err)
	}
	cover, err := CompressCover(testCover(t, 200, 200, false))
	if err != nil {
		t.Fatal(err)
	}
	if err := Embed(path, Metadata{Title: "One"}, &cover); err != nil {
		t.Fatal(err)
	}
	if err := Embed(path, Metadata{Title: "Two"}, &cover); err != nil {
		t.Fatal(err)
	}
	tagFile, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	defer tagFile.Close()
	parsed, err := tag.ReadFrom(tagFile)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Title() != "Two" {
		t.Fatalf("title = %q", parsed.Title())
	}
}

func TestEmbedFLACWritesVorbisCommentAndPicture(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "song.flac")
	var flac bytes.Buffer
	flac.WriteString("fLaC")
	// A minimal STREAMINFO metadata block (34 bytes), marked as last.
	flac.Write([]byte{0x80, 0x00, 0x00, 0x22})
	flac.Write(make([]byte, 34))
	flac.Write([]byte{0xff, 0xf8, 0x69, 0x08, 0x00, 0x00, 0x00, 0x00})
	if err := os.WriteFile(path, flac.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}
	cover, err := CompressCover(testCover(t, 300, 300, false))
	if err != nil {
		t.Fatal(err)
	}
	if err := Embed(path, Metadata{Title: "Title", Artist: "Artist", Album: "Album"}, &cover); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, needle := range [][]byte{
		[]byte("TITLE=Title"), []byte("ARTIST=Artist"), []byte("ALBUM=Album"),
		[]byte("image/jpeg"),
	} {
		if !bytes.Contains(data, needle) {
			t.Fatalf("FLAC output missing %q", needle)
		}
	}
	if !bytes.HasSuffix(data, []byte{0xff, 0xf8, 0x69, 0x08, 0x00, 0x00, 0x00, 0x00}) {
		t.Fatal("FLAC audio frame payload was not preserved")
	}
	// Embedding again replaces old comments/picture blocks instead of stacking.
	if err := Embed(path, Metadata{Title: "Second", Artist: "Artist", Album: "Album"}, nil); err != nil {
		t.Fatal(err)
	}
	data, err = os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(data, []byte("TITLE=Title")) || !bytes.Contains(data, []byte("TITLE=Second")) {
		t.Fatal("FLAC comments were not replaced")
	}
	if bytes.Contains(data, []byte("image/jpeg")) {
		t.Fatal("FLAC cover should be removed when cover is nil")
	}
}

func buildTestMP4(moovBeforeMdat bool, audio []byte) []byte {
	return buildTestMP4WithHeader(moovBeforeMdat, audio, false)
}

func buildTestMP4WithHeader(moovBeforeMdat bool, audio []byte, largeMdat bool) []byte {
	box := func(typ string, body []byte) []byte {
		out := make([]byte, 8+len(body))
		binary.BigEndian.PutUint32(out[:4], uint32(len(out)))
		copy(out[4:8], typ)
		copy(out[8:], body)
		return out
	}
	ftyp := box("ftyp", append([]byte("M4A "), make([]byte, 8)...))
	makeMoov := func(chunkOffset uint32) []byte {
		stcoBody := make([]byte, 8)
		binary.BigEndian.PutUint32(stcoBody[4:], 1)
		offsetBytes := make([]byte, 4)
		binary.BigEndian.PutUint32(offsetBytes, chunkOffset)
		stcoBody = append(stcoBody, offsetBytes...)
		stbl := box("stbl", box("stco", stcoBody))
		minf := box("minf", stbl)
		mdia := box("mdia", minf)
		trak := box("trak", mdia)
		return box("moov", trak)
	}
	mdat := box("mdat", audio)
	if largeMdat {
		mdat = make([]byte, 16+len(audio))
		binary.BigEndian.PutUint32(mdat[:4], 1)
		copy(mdat[4:8], "mdat")
		binary.BigEndian.PutUint64(mdat[8:16], uint64(len(mdat)))
		copy(mdat[16:], audio)
	}
	if moovBeforeMdat {
		probe := makeMoov(0)
		offset := uint32(len(ftyp) + len(probe) + 8)
		if largeMdat {
			offset += 8
		}
		moov := makeMoov(offset)
		return append(append(append([]byte{}, ftyp...), moov...), mdat...)
	}
	offset := uint32(len(ftyp) + 8)
	if largeMdat {
		offset += 8
	}
	moov := makeMoov(offset)
	return append(append(append([]byte{}, ftyp...), mdat...), moov...)
}

func mp4TestChunkOffset(t *testing.T, data []byte) uint32 {
	t.Helper()
	idx := bytes.Index(data, []byte("stco"))
	if idx < 0 || idx+16 > len(data) {
		t.Fatal("stco box not found")
	}
	count := binary.BigEndian.Uint32(data[idx+8 : idx+12])
	if count != 1 {
		t.Fatalf("stco count = %d", count)
	}
	return binary.BigEndian.Uint32(data[idx+12 : idx+16])
}

func TestEmbedMP4UpdatesChunkOffsetsAndPreservesAudio(t *testing.T) {
	dir := t.TempDir()
	cover, err := CompressCover(testCover(t, 600, 400, false))
	if err != nil {
		t.Fatal(err)
	}
	audio := bytes.Repeat([]byte{0x11, 0x22, 0x33, 0x44}, 32)
	for _, tc := range []struct {
		moovBefore bool
		largeMdat  bool
		name       string
	}{
		{true, false, "before"},
		{false, false, "after"},
		{false, true, "after-large-mdat"},
	} {
		name := tc.name
		path := filepath.Join(dir, name+".m4a")
		original := buildTestMP4WithHeader(tc.moovBefore, audio, tc.largeMdat)
		if err := os.WriteFile(path, original, 0o600); err != nil {
			t.Fatal(err)
		}
		if err := Embed(path, Metadata{Title: "Song", Artist: "Artist", Album: "Album"}, &cover); err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		data, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		for _, needle := range [][]byte{[]byte("Song"), []byte("Artist"), []byte("Album"), cover.Data} {
			if !bytes.Contains(data, needle) {
				t.Fatalf("%s: embedded payload missing", name)
			}
		}
		offset := mp4TestChunkOffset(t, data)
		if !bytes.Equal(data[int(offset):int(offset)+len(audio)], audio) {
			t.Fatalf("%s: audio chunk offset %d is wrong", name, offset)
		}
		if err := Embed(path, Metadata{Title: "Second", Artist: "Artist", Album: "Album"}, nil); err != nil {
			t.Fatalf("%s second embed: %v", name, err)
		}
		data, err = os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		if bytes.Contains(data, []byte("Song")) || !bytes.Contains(data, []byte("Second")) {
			t.Fatalf("%s: title was not replaced", name)
		}
		if bytes.Contains(data, cover.Data) {
			t.Fatalf("%s: cover was not removed", name)
		}
		if bytes.Count(data, []byte("covr")) > 0 {
			t.Fatalf("%s: cover item still present", name)
		}
		offset = mp4TestChunkOffset(t, data)
		if !bytes.Equal(data[int(offset):int(offset)+len(audio)], audio) {
			t.Fatalf("%s: audio chunk offset after replacement is wrong", name)
		}
	}
}
