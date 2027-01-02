package mediafile

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"image"
	_ "image/gif"
	"image/jpeg"
	"image/png"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/bogem/id3v2/v2"
	"golang.org/x/image/draw"
	_ "golang.org/x/image/webp"
)

const (
	CoverMaxEdge     = 800
	CoverJPEGQuality = 85
)

// Metadata holds the common display tags written into audio files.
type Metadata struct {
	Title  string
	Artist string
	Album  string
}

// Cover is a compressed cover image ready to embed into a tag container.
type Cover struct {
	Data     []byte
	MimeType string
}

// SupportedFormat reports whether tag writing is implemented for ext.
func SupportedFormat(ext string) bool {
	switch strings.ToLower(strings.TrimPrefix(ext, ".")) {
	case "mp3", "flac", "m4a", "mp4", "m4b":
		return true
	}
	return false
}

// CompressCover resizes the image so its longest edge is at most CoverMaxEdge
// and stores opaque images as JPEG at CoverJPEGQuality. Transparent PNGs stay
// PNG so alpha is preserved.
func CompressCover(data []byte) (Cover, error) {
	img, _, err := image.Decode(bytes.NewReader(data))
	if err != nil {
		return Cover{}, fmt.Errorf("decode cover: %w", err)
	}
	bounds := img.Bounds()
	width, height := bounds.Dx(), bounds.Dy()
	if width <= 0 || height <= 0 {
		return Cover{}, errors.New("cover image has no pixels")
	}
	targetW, targetH := width, height
	if width > CoverMaxEdge || height > CoverMaxEdge {
		if width >= height {
			targetW = CoverMaxEdge
			targetH = max(1, height*CoverMaxEdge/width)
		} else {
			targetH = CoverMaxEdge
			targetW = max(1, width*CoverMaxEdge/height)
		}
	}
	var resized image.Image = img
	if targetW != width || targetH != height {
		dst := image.NewRGBA(image.Rect(0, 0, targetW, targetH))
		draw.CatmullRom.Scale(dst, dst.Bounds(), img, bounds, draw.Over, nil)
		resized = dst
	}
	var out bytes.Buffer
	if imageHasTransparency(resized) {
		encoder := png.Encoder{CompressionLevel: png.BestCompression}
		if err := encoder.Encode(&out, resized); err != nil {
			return Cover{}, fmt.Errorf("encode cover png: %w", err)
		}
		return Cover{Data: out.Bytes(), MimeType: "image/png"}, nil
	}
	if err := jpeg.Encode(&out, resized, &jpeg.Options{Quality: CoverJPEGQuality}); err != nil {
		return Cover{}, fmt.Errorf("encode cover jpeg: %w", err)
	}
	return Cover{Data: out.Bytes(), MimeType: "image/jpeg"}, nil
}

func imageHasTransparency(img image.Image) bool {
	bounds := img.Bounds()
	switch typed := img.(type) {
	case *image.NRGBA:
		for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
			for x := bounds.Min.X; x < bounds.Max.X; x++ {
				if typed.NRGBAAt(x, y).A < 255 {
					return true
				}
			}
		}
	case *image.RGBA:
		for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
			for x := bounds.Min.X; x < bounds.Max.X; x++ {
				if typed.RGBAAt(x, y).A < 255 {
					return true
				}
			}
		}
	case *image.NRGBA64:
		for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
			for x := bounds.Min.X; x < bounds.Max.X; x++ {
				if typed.NRGBA64At(x, y).A < 0xffff {
					return true
				}
			}
		}
	case *image.RGBA64:
		for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
			for x := bounds.Min.X; x < bounds.Max.X; x++ {
				if typed.RGBA64At(x, y).A < 0xffff {
					return true
				}
			}
		}
	case *image.Paletted:
		for _, c := range typed.Palette {
			_, _, _, a := c.RGBA()
			if a < 0xffff {
				return true
			}
		}
	}
	return false
}

// Embed writes title/artist/album tags and an optional compressed cover into
// path using an atomic temp-file replacement. The original file is untouched
// if any step fails.
func Embed(path string, meta Metadata, cover *Cover) error {
	ext := strings.ToLower(strings.TrimPrefix(filepath.Ext(path), "."))
	if !SupportedFormat(ext) {
		return fmt.Errorf("unsupported tag format: %s", ext)
	}
	info, err := os.Stat(path)
	if err != nil {
		return err
	}
	if info.IsDir() {
		return errors.New("tag target is a directory")
	}
	temp, err := os.CreateTemp(filepath.Dir(path), ".qilv-tag-*")
	if err != nil {
		return err
	}
	tempPath := temp.Name()
	cleanup := true
	defer func() {
		_ = temp.Close()
		if cleanup {
			_ = os.Remove(tempPath)
		}
	}()
	source, err := os.Open(path)
	if err != nil {
		return err
	}
	if _, err := io.Copy(temp, source); err != nil {
		_ = source.Close()
		return err
	}
	_ = source.Close()
	if err := temp.Close(); err != nil {
		return err
	}
	switch ext {
	case "mp3":
		err = embedMP3(tempPath, meta, cover)
	case "flac":
		err = embedFLAC(tempPath, meta, cover)
	default:
		err = embedMP4(tempPath, meta, cover)
	}
	if err != nil {
		return err
	}
	if err := os.Chmod(tempPath, info.Mode().Perm()); err != nil {
		return err
	}
	if err := os.Rename(tempPath, path); err != nil {
		// Windows cannot replace an existing file with os.Rename.
		if removeErr := os.Remove(path); removeErr != nil {
			return err
		}
		if err := os.Rename(tempPath, path); err != nil {
			return err
		}
	}
	cleanup = false
	return nil
}

func embedMP3(path string, meta Metadata, cover *Cover) error {
	probe, err := os.Open(path)
	if err != nil {
		return err
	}
	head := make([]byte, 4)
	_, readErr := io.ReadFull(probe, head)
	_ = probe.Close()
	isID3 := readErr == nil && string(head[:3]) == "ID3"
	isFrame := readErr == nil && head[0] == 0xff && head[1]&0xe0 == 0xe0
	if !isID3 && !isFrame {
		return errors.New("file is not a valid MP3 stream")
	}
	tag, err := id3v2.Open(path, id3v2.Options{Parse: true})
	if err != nil {
		return fmt.Errorf("open mp3 tag: %w", err)
	}
	defer tag.Close()
	tag.SetDefaultEncoding(id3v2.EncodingUTF8)
	tag.SetTitle(meta.Title)
	tag.SetArtist(meta.Artist)
	tag.SetAlbum(meta.Album)
	tag.DeleteFrames(tag.CommonID("Attached picture"))
	if cover != nil && len(cover.Data) > 0 {
		tag.AddAttachedPicture(id3v2.PictureFrame{
			Encoding:    id3v2.EncodingISO,
			MimeType:    cover.MimeType,
			PictureType: id3v2.PTFrontCover,
			Description: "Cover",
			Picture:     cover.Data,
		})
	}
	if err := tag.Save(); err != nil {
		return fmt.Errorf("save mp3 tag: %w", err)
	}
	return nil
}

func embedFLAC(path string, meta Metadata, cover *Cover) error {
	source, err := os.Open(path)
	if err != nil {
		return err
	}
	defer source.Close()
	header := make([]byte, 4)
	if _, err := io.ReadFull(source, header); err != nil || string(header) != "fLaC" {
		return errors.New("not a FLAC stream")
	}
	type block struct {
		typ  byte
		data []byte
	}
	blocks := make([]block, 0, 8)
	for {
		blockHeader := make([]byte, 4)
		if _, err := io.ReadFull(source, blockHeader); err != nil {
			return fmt.Errorf("read FLAC metadata: %w", err)
		}
		last := blockHeader[0]&0x80 != 0
		typ := blockHeader[0] & 0x7f
		length := int(blockHeader[1])<<16 | int(blockHeader[2])<<8 | int(blockHeader[3])
		if length < 0 || length > 64*1024*1024 {
			return errors.New("invalid FLAC metadata block")
		}
		if typ != 4 && typ != 6 {
			data := make([]byte, length)
			if _, err := io.ReadFull(source, data); err != nil {
				return fmt.Errorf("read FLAC block: %w", err)
			}
			blocks = append(blocks, block{typ: typ, data: data})
		} else if _, err := io.CopyN(io.Discard, source, int64(length)); err != nil {
			return fmt.Errorf("skip FLAC block: %w", err)
		}
		if last {
			break
		}
	}
	vorbis := buildVorbisComment(meta)
	blocks = append(blocks, block{typ: 4, data: vorbis})
	if cover != nil && len(cover.Data) > 0 {
		blocks = append(blocks, block{typ: 6, data: buildFLACPicture(*cover)})
	}
	var out bytes.Buffer
	out.WriteString("fLaC")
	for i, b := range blocks {
		headerByte := b.typ & 0x7f
		if i == len(blocks)-1 {
			headerByte |= 0x80
		}
		out.WriteByte(headerByte)
		out.WriteByte(byte(len(b.data) >> 16))
		out.WriteByte(byte(len(b.data) >> 8))
		out.WriteByte(byte(len(b.data)))
		out.Write(b.data)
	}
	if _, err := io.Copy(&out, source); err != nil {
		return fmt.Errorf("copy FLAC frames: %w", err)
	}
	if err := os.WriteFile(path, out.Bytes(), 0o600); err != nil {
		return err
	}
	return nil
}

func buildVorbisComment(meta Metadata) []byte {
	comments := make([]string, 0, 3)
	if value := strings.TrimSpace(meta.Title); value != "" {
		comments = append(comments, "TITLE="+value)
	}
	if value := strings.TrimSpace(meta.Artist); value != "" {
		comments = append(comments, "ARTIST="+value)
	}
	if value := strings.TrimSpace(meta.Album); value != "" {
		comments = append(comments, "ALBUM="+value)
	}
	var buf bytes.Buffer
	vendor := "qilv"
	_ = binary.Write(&buf, binary.LittleEndian, uint32(len(vendor)))
	buf.WriteString(vendor)
	_ = binary.Write(&buf, binary.LittleEndian, uint32(len(comments)))
	for _, comment := range comments {
		_ = binary.Write(&buf, binary.LittleEndian, uint32(len(comment)))
		buf.WriteString(comment)
	}
	return buf.Bytes()
}

func buildFLACPicture(cover Cover) []byte {
	var buf bytes.Buffer
	_ = binary.Write(&buf, binary.BigEndian, uint32(3)) // front cover
	_ = binary.Write(&buf, binary.BigEndian, uint32(len(cover.MimeType)))
	buf.WriteString(cover.MimeType)
	description := "Cover"
	_ = binary.Write(&buf, binary.BigEndian, uint32(len(description)))
	buf.WriteString(description)
	width, height := 0, 0
	if config, _, err := image.DecodeConfig(bytes.NewReader(cover.Data)); err == nil {
		width, height = config.Width, config.Height
	}
	_ = binary.Write(&buf, binary.BigEndian, uint32(width))
	_ = binary.Write(&buf, binary.BigEndian, uint32(height))
	_ = binary.Write(&buf, binary.BigEndian, uint32(24))
	_ = binary.Write(&buf, binary.BigEndian, uint32(0))
	_ = binary.Write(&buf, binary.BigEndian, uint32(len(cover.Data)))
	buf.Write(cover.Data)
	return buf.Bytes()
}
