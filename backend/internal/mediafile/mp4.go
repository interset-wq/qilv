package mediafile

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

const maxMoovBytes = 128 << 20

type mp4Box struct {
	typ    string
	offset int64
	header int64
	size   int64
}

type rawMP4Box struct {
	typ  string
	body []byte
}

type mp4FileBox struct {
	mp4Box
}

func parseRawMP4Boxes(data []byte) ([]rawMP4Box, error) {
	boxes := make([]rawMP4Box, 0, 8)
	for pos := 0; pos < len(data); {
		if len(data)-pos < 8 {
			return nil, errors.New("truncated MP4 box header")
		}
		size32 := binary.BigEndian.Uint32(data[pos : pos+4])
		typ := string(data[pos+4 : pos+8])
		header := 8
		size := int64(size32)
		switch size32 {
		case 0:
			size = int64(len(data) - pos)
		case 1:
			if len(data)-pos < 16 {
				return nil, errors.New("truncated MP4 large box header")
			}
			large := binary.BigEndian.Uint64(data[pos+8 : pos+16])
			if large > uint64(len(data)-pos) || large < 16 {
				return nil, errors.New("invalid MP4 large box size")
			}
			size = int64(large)
			header = 16
		}
		if size < int64(header) || int64(pos)+size > int64(len(data)) {
			return nil, fmt.Errorf("invalid MP4 box %q size %d", typ, size)
		}
		boxes = append(boxes, rawMP4Box{
			typ:  typ,
			body: data[pos+header : pos+int(size)],
		})
		pos += int(size)
	}
	return boxes, nil
}

func readMP4BoxAt(f *os.File, offset, limit int64) (mp4Box, error) {
	if offset+8 > limit {
		return mp4Box{}, errors.New("truncated MP4 box header")
	}
	header := make([]byte, 16)
	if _, err := f.ReadAt(header[:8], offset); err != nil {
		return mp4Box{}, err
	}
	size32 := binary.BigEndian.Uint32(header[:4])
	typ := string(header[4:8])
	boxHeader := int64(8)
	var size int64
	switch size32 {
	case 0:
		size = limit - offset
	case 1:
		if offset+16 > limit {
			return mp4Box{}, errors.New("truncated MP4 large box header")
		}
		if _, err := io.ReadFull(io.NewSectionReader(f, offset+8, 8), header[8:16]); err != nil {
			return mp4Box{}, err
		}
		large := binary.BigEndian.Uint64(header[8:16])
		if large > uint64(limit-offset) || large < 16 {
			return mp4Box{}, errors.New("invalid MP4 large box size")
		}
		size = int64(large)
		boxHeader = 16
	default:
		size = int64(size32)
	}
	if size < boxHeader || offset+size > limit {
		return mp4Box{}, fmt.Errorf("invalid MP4 box %q size %d", typ, size)
	}
	return mp4Box{typ: typ, offset: offset, header: boxHeader, size: size}, nil
}

func listMP4FileBoxes(f *os.File, fileSize int64) ([]mp4FileBox, error) {
	boxes := make([]mp4FileBox, 0, 8)
	for offset := int64(0); offset < fileSize; {
		box, err := readMP4BoxAt(f, offset, fileSize)
		if err != nil {
			return nil, err
		}
		boxes = append(boxes, mp4FileBox{mp4Box: box})
		offset += box.size
	}
	return boxes, nil
}

func makeMP4Box(typ string, body []byte) ([]byte, error) {
	size := len(body) + 8
	if int64(size) > int64(^uint32(0)) {
		return nil, errors.New("MP4 box is too large")
	}
	out := make([]byte, 0, size)
	var header [8]byte
	binary.BigEndian.PutUint32(header[:4], uint32(size))
	copy(header[4:], typ)
	out = append(out, header[:]...)
	out = append(out, body...)
	return out, nil
}

func mp4DataBox(dataType uint32, payload []byte) ([]byte, error) {
	body := make([]byte, 8+len(payload))
	binary.BigEndian.PutUint32(body[:4], dataType)
	binary.BigEndian.PutUint32(body[4:8], 0)
	copy(body[8:], payload)
	return makeMP4Box("data", body)
}

func mp4TextItem(name, value string) ([]byte, error) {
	data, err := mp4DataBox(1, []byte(value))
	if err != nil {
		return nil, err
	}
	return makeMP4Box(name, data)
}

func mp4CoverItem(cover Cover) ([]byte, error) {
	dataType := uint32(13) // JPEG
	if strings.Contains(cover.MimeType, "png") {
		dataType = 14
	}
	data, err := mp4DataBox(dataType, cover.Data)
	if err != nil {
		return nil, err
	}
	return makeMP4Box("covr", data)
}

func replaceOrAppendBox(parent []rawMP4Box, typ string, replacement []byte) ([]byte, error) {
	found := false
	var out bytes.Buffer
	for _, child := range parent {
		raw := child.body
		if child.typ == typ {
			if found {
				continue
			}
			found = true
			if replacement != nil {
				box, err := makeMP4Box(typ, replacement)
				if err != nil {
					return nil, err
				}
				out.Write(box)
			}
			continue
		}
		box, err := makeMP4Box(child.typ, raw)
		if err != nil {
			return nil, err
		}
		out.Write(box)
	}
	if !found && replacement != nil {
		box, err := makeMP4Box(typ, replacement)
		if err != nil {
			return nil, err
		}
		out.Write(box)
	}
	return out.Bytes(), nil
}

func buildMP4Ilst(existing []byte, meta Metadata, cover *Cover) ([]byte, error) {
	var boxes []rawMP4Box
	if len(existing) > 0 {
		parsed, err := parseRawMP4Boxes(existing)
		if err != nil {
			return nil, fmt.Errorf("parse MP4 ilst: %w", err)
		}
		boxes = parsed
	}
	remove := map[string]bool{
		"\xa9nam": true, "\xa9ART": true, "\xa9alb": true, "covr": true,
	}
	var body bytes.Buffer
	for _, item := range boxes {
		if remove[item.typ] {
			continue
		}
		box, err := makeMP4Box(item.typ, item.body)
		if err != nil {
			return nil, err
		}
		body.Write(box)
	}
	if value := strings.TrimSpace(meta.Title); value != "" {
		box, err := mp4TextItem("\xa9nam", value)
		if err != nil {
			return nil, err
		}
		body.Write(box)
	}
	if value := strings.TrimSpace(meta.Artist); value != "" {
		box, err := mp4TextItem("\xa9ART", value)
		if err != nil {
			return nil, err
		}
		body.Write(box)
	}
	if value := strings.TrimSpace(meta.Album); value != "" {
		box, err := mp4TextItem("\xa9alb", value)
		if err != nil {
			return nil, err
		}
		body.Write(box)
	}
	if cover != nil && len(cover.Data) > 0 {
		box, err := mp4CoverItem(*cover)
		if err != nil {
			return nil, err
		}
		body.Write(box)
	}
	return body.Bytes(), nil
}

func buildMP4Meta(existingMeta, ilst []byte) ([]byte, error) {
	if len(existingMeta) < 4 {
		return nil, errors.New("MP4 meta box is truncated")
	}
	versionFlags := existingMeta[:4]
	children, err := parseRawMP4Boxes(existingMeta[4:])
	if err != nil {
		return nil, fmt.Errorf("parse MP4 meta: %w", err)
	}
	rebuilt, err := replaceOrAppendBox(children, "ilst", ilst)
	if err != nil {
		return nil, err
	}
	return append(append([]byte{}, versionFlags...), rebuilt...), nil
}

func buildMP4Moov(oldMoov []byte, meta Metadata, cover *Cover) ([]byte, error) {
	if len(oldMoov) < 8 {
		return nil, errors.New("MP4 moov box is truncated")
	}
	moovBody := oldMoov[8:]
	children, err := parseRawMP4Boxes(moovBody)
	if err != nil {
		return nil, fmt.Errorf("parse MP4 moov: %w", err)
	}
	var oldUdta []byte
	for _, child := range children {
		if child.typ == "udta" {
			oldUdta = child.body
			break
		}
	}
	var udtaChildren []rawMP4Box
	if len(oldUdta) > 0 {
		udtaChildren, err = parseRawMP4Boxes(oldUdta)
		if err != nil {
			return nil, fmt.Errorf("parse MP4 udta: %w", err)
		}
	}
	var oldMeta []byte
	for _, child := range udtaChildren {
		if child.typ == "meta" {
			oldMeta = child.body
			break
		}
	}
	var existingIlst []byte
	if len(oldMeta) >= 4 {
		metaChildren, err := parseRawMP4Boxes(oldMeta[4:])
		if err != nil {
			return nil, fmt.Errorf("parse MP4 meta: %w", err)
		}
		for _, child := range metaChildren {
			if child.typ == "ilst" {
				existingIlst = child.body
				break
			}
		}
	}
	ilst, err := buildMP4Ilst(existingIlst, meta, cover)
	if err != nil {
		return nil, err
	}
	var metaBody []byte
	if len(oldMeta) == 0 {
		// Minimal iTunes metadata handler plus ilst.
		handler := make([]byte, 24)
		copy(handler[8:12], "mdir")
		copy(handler[12:16], "appl")
		hdlrBox, err := makeMP4Box("hdlr", handler)
		if err != nil {
			return nil, err
		}
		ilstBox, err := makeMP4Box("ilst", ilst)
		if err != nil {
			return nil, err
		}
		metaBody = append([]byte{0, 0, 0, 0}, hdlrBox...)
		metaBody = append(metaBody, ilstBox...)
	} else {
		metaBody, err = buildMP4Meta(oldMeta, ilst)
		if err != nil {
			return nil, err
		}
	}
	newUdta, err := replaceOrAppendBox(udtaChildren, "meta", metaBody)
	if err != nil {
		return nil, err
	}
	newMoovBody, err := replaceOrAppendBox(children, "udta", newUdta)
	if err != nil {
		return nil, err
	}
	return makeMP4Box("moov", newMoovBody)
}

func walkMP4Children(data []byte, fn func(typ string, body []byte, start, end int) error) error {
	for pos := 0; pos < len(data); {
		if len(data)-pos < 8 {
			return errors.New("truncated MP4 box header")
		}
		size32 := binary.BigEndian.Uint32(data[pos : pos+4])
		typ := string(data[pos+4 : pos+8])
		header := 8
		size := int64(size32)
		if size32 == 1 {
			if len(data)-pos < 16 {
				return errors.New("truncated MP4 large box header")
			}
			large := binary.BigEndian.Uint64(data[pos+8 : pos+16])
			if large > uint64(len(data)-pos) || large < 16 {
				return errors.New("invalid MP4 large box size")
			}
			size = int64(large)
			header = 16
		} else if size32 == 0 {
			size = int64(len(data) - pos)
		}
		if size < int64(header) || int64(pos)+size > int64(len(data)) {
			return fmt.Errorf("invalid MP4 box %q size %d", typ, size)
		}
		if err := fn(typ, data[pos+header:pos+int(size)], pos, pos+int(size)); err != nil {
			return err
		}
		pos += int(size)
	}
	return nil
}

func adjustMP4ChunkOffsets(moov []byte, oldMoovEnd, delta int64) error {
	if delta == 0 || len(moov) < 8 {
		return nil
	}
	adjustBox := func(typ string, body []byte) error {
		// FullBox: 4 bytes version/flags, 4 bytes entry count, then entries.
		if len(body) < 8 {
			return errors.New("truncated MP4 chunk offset box")
		}
		count := binary.BigEndian.Uint32(body[4:8])
		width := 4
		if typ == "co64" {
			width = 8
		}
		needed := 8 + int64(count)*int64(width)
		if int64(len(body)) < needed {
			return errors.New("invalid MP4 chunk offset box size")
		}
		for i := uint32(0); i < count; i++ {
			entry := 8 + int(i)*width
			if width == 4 {
				offset := int64(binary.BigEndian.Uint32(body[entry : entry+4]))
				if offset >= oldMoovEnd {
					offset += delta
					if offset < 0 || offset > int64(^uint32(0)) {
						return errors.New("MP4 chunk offset overflow")
					}
					binary.BigEndian.PutUint32(body[entry:entry+4], uint32(offset))
				}
			} else {
				offset := int64(binary.BigEndian.Uint64(body[entry : entry+8]))
				if offset >= oldMoovEnd {
					offset += delta
					if offset < 0 {
						return errors.New("MP4 chunk offset overflow")
					}
					binary.BigEndian.PutUint64(body[entry:entry+8], uint64(offset))
				}
			}
		}
		return nil
	}
	var walk func(body []byte, path string) error
	walk = func(body []byte, path string) error {
		return walkMP4Children(body, func(typ string, child []byte, start, end int) error {
			nextPath := path + "." + typ
			if nextPath == ".moov.trak.mdia.minf.stbl.stco" ||
				nextPath == ".moov.trak.mdia.minf.stbl.co64" {
				return adjustBox(typ, child)
			}
			if typ == "moov" || typ == "trak" || typ == "mdia" || typ == "minf" || typ == "stbl" {
				return walk(child, nextPath)
			}
			return nil
		})
	}
	return walk(moov, "")
}

func embedMP4(path string, meta Metadata, cover *Cover) error {
	source, err := os.Open(path)
	if err != nil {
		return err
	}
	info, err := source.Stat()
	if err != nil {
		_ = source.Close()
		return err
	}
	boxes, err := listMP4FileBoxes(source, info.Size())
	if err != nil {
		_ = source.Close()
		return fmt.Errorf("parse MP4 boxes: %w", err)
	}
	var moovBox *mp4FileBox
	for i := range boxes {
		if boxes[i].typ == "moov" {
			moovBox = &boxes[i]
			break
		}
	}
	if moovBox == nil {
		_ = source.Close()
		return errors.New("MP4 moov box not found")
	}
	moovSize := moovBox.size - moovBox.header
	if moovSize < 0 || moovSize > maxMoovBytes {
		_ = source.Close()
		return errors.New("MP4 moov box is too large")
	}
	oldMoov := make([]byte, moovBox.size)
	if _, err := source.ReadAt(oldMoov, moovBox.offset); err != nil {
		_ = source.Close()
		return err
	}
	// buildMP4Moov expects an 8-byte box header before the moov body. For a
	// 64-bit header we normalize the header to 32-bit when rebuilding.
	moovForParse := oldMoov
	if moovBox.header > 8 {
		moovForParse = make([]byte, 8+int(moovSize))
		binary.BigEndian.PutUint32(moovForParse[:4], uint32(8+moovSize))
		copy(moovForParse[4:8], "moov")
		copy(moovForParse[8:], oldMoov[moovBox.header:])
	}
	newMoov, err := buildMP4Moov(moovForParse, meta, cover)
	if err != nil {
		_ = source.Close()
		return err
	}
	delta := int64(len(newMoov)) - moovBox.size
	if err := adjustMP4ChunkOffsets(newMoov, moovBox.offset+moovBox.size, delta); err != nil {
		_ = source.Close()
		return err
	}
	temp, err := os.CreateTemp(filepath.Dir(path), ".qilv-mp4-*")
	if err != nil {
		_ = source.Close()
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
	for _, box := range boxes {
		if box.typ == "moov" {
			if _, err := temp.Write(newMoov); err != nil {
				_ = source.Close()
				return err
			}
			continue
		}
		if _, err := source.Seek(box.offset, io.SeekStart); err != nil {
			_ = source.Close()
			return err
		}
		if _, err := io.CopyN(temp, source, box.size); err != nil {
			_ = source.Close()
			return err
		}
	}
	_ = source.Close()
	if err := temp.Close(); err != nil {
		return err
	}
	if err := os.Rename(tempPath, path); err != nil {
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
