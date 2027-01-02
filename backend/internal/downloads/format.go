package downloads

import (
	"io"
	"os"
)

// detectAudioFormat sniffs the leading bytes of a downloaded file so the
// saved filename always matches the actual container instead of the catalog
// hint. Unknown payloads keep the requested format.
func detectAudioFormat(path string) string {
	file, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer file.Close()
	buf := make([]byte, 16)
	n, err := io.ReadFull(file, buf)
	if err != nil && n == 0 {
		return ""
	}
	return audioFormatFromHeader(buf[:n])
}

func audioFormatFromHeader(header []byte) string {
	if len(header) >= 4 {
		switch string(header[:4]) {
		case "fLaC":
			return "flac"
		case "OggS":
			return "ogg"
		case "RIFF":
			if len(header) >= 12 && string(header[8:12]) == "WAVE" {
				return "wav"
			}
		case "MAC ":
			return "ape"
		case "wvpk":
			return "wv"
		}
	}
	if len(header) >= 3 && string(header[:3]) == "ID3" {
		return "mp3"
	}
	if len(header) >= 8 && string(header[4:8]) == "ftyp" {
		return "m4a"
	}
	if len(header) >= 4 &&
		header[0] == 0x30 && header[1] == 0x26 &&
		header[2] == 0xB2 && header[3] == 0x75 {
		return "wma"
	}
	if len(header) >= 2 && header[0] == 0xFF && (header[1]&0xF6) == 0xF0 {
		return "aac"
	}
	if len(header) >= 2 && header[0] == 0xFF && (header[1]&0xE0) == 0xE0 {
		// MPEG audio frame sync (MP3 without an ID3 tag).
		if len(header) >= 3 && (header[2]&0x06) != 0 {
			return "mp3"
		}
	}
	return ""
}
