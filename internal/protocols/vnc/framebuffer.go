package vncproto

import (
	"bytes"
	"compress/zlib"
	"encoding/binary"
	"errors"
	"image"
	"image/draw"
	"image/jpeg"
	"io"
	"sync"
	"time"
)

const (
	encRaw         int32 = 0
	encCopyRect    int32 = 1
	encZlib        int32 = 6
	encDesktopSize int32 = -223

	wireCodecJPEG byte = 1
)

// Framebuffer maintains a server-side RGBA image of the remote VNC/ARD screen,
// decodes RFB encodings (Raw, CopyRect, Zlib, DesktopSize), coalesces dirty
// rectangles, and encodes adaptive JPEG tiles for low-bandwidth WebSockets.
type Framebuffer struct {
	mu     sync.Mutex
	img    *image.RGBA
	width  int
	height int

	zlibBuf *bytes.Buffer
	zlibRdr io.ReadCloser
}

// NewFramebuffer allocates an RGBA framebuffer of size w x h.
func NewFramebuffer(w, h int) *Framebuffer {
	if w <= 0 {
		w = 1
	}
	if h <= 0 {
		h = 1
	}
	return &Framebuffer{
		img:    image.NewRGBA(image.Rect(0, 0, w, h)),
		width:  w,
		height: h,
	}
}

// Close releases any persistent zlib decompression state.
func (fb *Framebuffer) Close() {
	fb.mu.Lock()
	defer fb.mu.Unlock()
	if fb.zlibRdr != nil {
		_ = fb.zlibRdr.Close()
		fb.zlibRdr = nil
	}
}

// Size returns current framebuffer dimensions.
func (fb *Framebuffer) Size() (int, int) {
	fb.mu.Lock()
	defer fb.mu.Unlock()
	return fb.width, fb.height
}

// Resize replaces the backing RGBA image (used for RFB DesktopSize pseudo-encoding).
func (fb *Framebuffer) Resize(w, h int) {
	if w <= 0 || h <= 0 || w > 8192 || h > 8192 {
		return
	}
	fb.mu.Lock()
	defer fb.mu.Unlock()
	fb.width = w
	fb.height = h
	fb.img = image.NewRGBA(image.Rect(0, 0, w, h))
}

// DecodeRect reads one RFB rectangle from r into the framebuffer and returns
// the dirty bounds plus whether a DesktopSize resize occurred.
func (fb *Framebuffer) DecodeRect(r io.Reader, rx, ry, rw, rh int, enc int32) (image.Rectangle, bool, error) {
	switch enc {
	case encDesktopSize:
		fb.Resize(rw, rh)
		return image.Rect(0, 0, rw, rh), true, nil

	case encRaw:
		nBytes := rw * rh * 4
		if nBytes <= 0 || nBytes > 64<<20 {
			return image.Rectangle{}, false, nil
		}
		buf := make([]byte, nBytes)
		if _, err := io.ReadFull(r, buf); err != nil {
			return image.Rectangle{}, false, err
		}
		return fb.blitRGBA(rx, ry, rw, rh, buf), false, nil

	case encCopyRect:
		var src [4]byte
		if _, err := io.ReadFull(r, src[:]); err != nil {
			return image.Rectangle{}, false, err
		}
		sx := int(binary.BigEndian.Uint16(src[0:2]))
		sy := int(binary.BigEndian.Uint16(src[2:4]))
		fb.mu.Lock()
		defer fb.mu.Unlock()
		dstRect := image.Rect(rx, ry, rx+rw, ry+rh).Intersect(fb.img.Bounds())
		if !dstRect.Empty() {
			tmp := image.NewRGBA(image.Rect(0, 0, dstRect.Dx(), dstRect.Dy()))
			draw.Draw(tmp, tmp.Bounds(), fb.img, image.Pt(sx, sy), draw.Src)
			draw.Draw(fb.img, dstRect, tmp, image.Point{}, draw.Src)
		}
		return dstRect, false, nil

	case encZlib:
		var lenHdr [4]byte
		if _, err := io.ReadFull(r, lenHdr[:]); err != nil {
			return image.Rectangle{}, false, err
		}
		compLen := int(binary.BigEndian.Uint32(lenHdr[:]))
		if compLen < 0 || compLen > 32<<20 {
			return image.Rectangle{}, false, errors.New("invalid zlib rect length")
		}
		comp := make([]byte, compLen)
		if _, err := io.ReadFull(r, comp); err != nil {
			return image.Rectangle{}, false, err
		}
		nBytes := rw * rh * 4
		if nBytes <= 0 || nBytes > 64<<20 {
			return image.Rectangle{}, false, nil
		}
		raw, err := fb.inflateZlib(comp, nBytes)
		if err != nil {
			return image.Rectangle{}, false, err
		}
		return fb.blitRGBA(rx, ry, rw, rh, raw), false, nil

	default:
		return image.Rectangle{}, false, errors.New("unsupported RFB encoding")
	}
}

func (fb *Framebuffer) inflateZlib(comp []byte, nBytes int) ([]byte, error) {
	fb.mu.Lock()
	defer fb.mu.Unlock()
	if fb.zlibBuf == nil {
		fb.zlibBuf = bytes.NewBuffer(comp)
		zr, err := zlib.NewReader(fb.zlibBuf)
		if err != nil {
			fb.zlibBuf = nil
			return nil, err
		}
		fb.zlibRdr = zr
	} else {
		_, _ = fb.zlibBuf.Write(comp)
	}
	out := make([]byte, nBytes)
	if _, err := io.ReadFull(fb.zlibRdr, out); err != nil {
		return nil, err
	}
	return out, nil
}

func (fb *Framebuffer) blitRGBA(rx, ry, rw, rh int, pixels []byte) image.Rectangle {
	fb.mu.Lock()
	defer fb.mu.Unlock()
	bounds := fb.img.Bounds()
	dst := image.Rect(rx, ry, rx+rw, ry+rh).Intersect(bounds)
	if dst.Empty() {
		return image.Rectangle{}
	}
	for y := dst.Min.Y; y < dst.Max.Y; y++ {
		srcRow := (y - ry) * rw * 4
		dstRow := fb.img.PixOffset(dst.Min.X, y)
		for x := dst.Min.X; x < dst.Max.X; x++ {
			so := srcRow + (x-rx)*4
			do := dstRow + (x-dst.Min.X)*4
			fb.img.Pix[do] = pixels[so]
			fb.img.Pix[do+1] = pixels[so+1]
			fb.img.Pix[do+2] = pixels[so+2]
			fb.img.Pix[do+3] = 255
		}
	}
	return dst
}

// EncodeDirtyJPEG crops dirty from the framebuffer and encodes a compact binary
// WebSocket frame:
//
//	[0]   uint8  codec (1 = JPEG)
//	[1]   uint8  quality (1..100)
//	[2:4] uint16 x
//	[4:6] uint16 y
//	[6:8] uint16 w
//	[8:10] uint16 h
//	[10:] JPEG bytes
func (fb *Framebuffer) EncodeDirtyJPEG(dirty image.Rectangle, quality int) ([]byte, error) {
	fb.mu.Lock()
	defer fb.mu.Unlock()

	r := dirty.Intersect(fb.img.Bounds())
	if r.Empty() {
		return nil, nil
	}
	if quality < 25 {
		quality = 25
	} else if quality > 92 {
		quality = 92
	}

	var buf bytes.Buffer
	var hdr [10]byte
	hdr[0] = wireCodecJPEG
	hdr[1] = byte(quality)
	binary.BigEndian.PutUint16(hdr[2:4], uint16(r.Min.X))
	binary.BigEndian.PutUint16(hdr[4:6], uint16(r.Min.Y))
	binary.BigEndian.PutUint16(hdr[6:8], uint16(r.Dx()))
	binary.BigEndian.PutUint16(hdr[8:10], uint16(r.Dy()))
	buf.Write(hdr[:])

	sub := fb.img.SubImage(r)
	if err := jpeg.Encode(&buf, sub, &jpeg.Options{Quality: quality}); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// EncodeSnapshotJPEG encodes the full framebuffer (downscaled to maxWidth if
// larger) as a compact JPEG for Session Recorder keyframes.
func (fb *Framebuffer) EncodeSnapshotJPEG(maxWidth, quality int) ([]byte, error) {
	fb.mu.Lock()
	defer fb.mu.Unlock()
	if fb.width <= 0 || fb.height <= 0 {
		return nil, nil
	}
	var src image.Image = fb.img
	if maxWidth > 0 && fb.width > maxWidth {
		scale := float64(maxWidth) / float64(fb.width)
		nh := int(float64(fb.height) * scale)
		if nh < 1 {
			nh = 1
		}
		dst := image.NewRGBA(image.Rect(0, 0, maxWidth, nh))
		// Fast nearest-neighbor downsample (zero external deps, very low CPU).
		for y := 0; y < nh; y++ {
			sy := y * fb.height / nh
			for x := 0; x < maxWidth; x++ {
				sx := x * fb.width / maxWidth
				so := fb.img.PixOffset(sx, sy)
				do := dst.PixOffset(x, y)
				dst.Pix[do] = fb.img.Pix[so]
				dst.Pix[do+1] = fb.img.Pix[so+1]
				dst.Pix[do+2] = fb.img.Pix[so+2]
				dst.Pix[do+3] = 255
			}
		}
		src = dst
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, src, &jpeg.Options{Quality: quality}); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// AdaptivePacer dynamically adjusts JPEG quality and minimum inter-frame delay
// based on measured client RTT / frame-ack latency so VNC/ARD stays smooth over
// Cloudflare tunnels, slow connections, and low-powered PCs.
type AdaptivePacer struct {
	mu       sync.Mutex
	mode     string // "auto" | "high" | "medium" | "low"
	avgRttMs float64
}

func NewAdaptivePacer() *AdaptivePacer {
	return &AdaptivePacer{mode: "auto", avgRttMs: 40}
}

func (p *AdaptivePacer) SetMode(mode string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	switch mode {
	case "high", "medium", "low", "auto":
		p.mode = mode
	}
}

func (p *AdaptivePacer) ObserveRTT(rttMs float64) {
	if rttMs <= 0 || rttMs > 10000 {
		return
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.avgRttMs = p.avgRttMs*0.7 + rttMs*0.3
}

func (p *AdaptivePacer) Settings() (quality int, minInterval time.Duration) {
	p.mu.Lock()
	defer p.mu.Unlock()
	switch p.mode {
	case "high":
		return 82, 40 * time.Millisecond
	case "medium":
		return 62, 75 * time.Millisecond
	case "low":
		return 42, 140 * time.Millisecond
	default: // auto
		switch {
		case p.avgRttMs < 80:
			return 78, 50 * time.Millisecond // ~20 fps on LAN / fast fiber
		case p.avgRttMs < 220:
			return 60, 85 * time.Millisecond // ~12 fps behind Cloudflare / WAN
		default:
			return 42, 160 * time.Millisecond // ~6 fps on slow 4G / slow PC
		}
	}
}
