using System;
using System.Drawing;
using System.IO;

// Reads the shooting orientation and the built-in camera preview from RAW, JPEG and TIFF files.
public static class RawInfo {
  static int U16(byte[] b, long p, bool le) { return le ? b[p] | b[p + 1] << 8 : b[p] << 8 | b[p + 1]; }
  static long U32(byte[] b, long p, bool le) { return le ? U16(b, p, true) + 65536L * U16(b, p + 2, true) : 65536L * U16(b, p, false) + U16(b, p + 2, false); }

  // Orientation tag from a TIFF structure that starts at "at". 0 = not found.
  static int FromTiff(byte[] b, long at) {
    if (at + 8 > b.Length) return 0;
    bool le = b[at] == 'I'; if (b[at] != b[at + 1] || (b[at] != 'I' && b[at] != 'M')) return 0;
    long ifd = at + U32(b, at + 4, le); if (ifd + 2 > b.Length) return 0;
    int n = U16(b, ifd, le);
    for (int i = 0; i < n; i++) { long e = ifd + 2 + i * 12; if (e + 12 > b.Length) return 0; if (U16(b, e, le) == 0x112) { int v = U16(b, e + 8, le); return v >= 1 && v <= 8 ? v : 0; } }
    return 0;
  }
  static int FromJpeg(byte[] b, long at) {
    long p = at + 2;
    while (p + 10 < b.Length && b[p] == 0xFF) {
      int m = b[p + 1]; if (m == 0xDA || m == 0xD9) break; int len = U16(b, p + 2, false);
      if (m == 0xE1 && b[p + 4] == 'E' && b[p + 5] == 'x' && b[p + 6] == 'i' && b[p + 7] == 'f') return FromTiff(b, p + 10);
      p += 2 + len;
    }
    return 0;
  }
  static bool Has(byte[] b, long p, string s) { if (p < 0 || p + s.Length > b.Length) return false; for (int i = 0; i < s.Length; i++) if (b[p + i] != s[i]) return false; return true; }

  static int Orientation(byte[] b) {
    if (Has(b, 0, "FUJIFILMCCD-RAW")) return FromJpeg(b, U32(b, 84, false));
    if (b[0] == 0xFF && b[1] == 0xD8) return FromJpeg(b, 0);
    if (Has(b, 4, "ftyp")) { for (long i = 0; i < Math.Min(b.Length - 12, 1 << 20); i++) if (b[i] == 'C' && Has(b, i, "CMT1")) return FromTiff(b, i + 4); return 0; }
    return FromTiff(b, 0);
  }
  // 1 to 8 as in EXIF. 0 = the file does not say.
  public static int Orientation(string file) { return Orientation(File.ReadAllBytes(file)); }

  // Largest ordinary JPEG stored in the file. Lossless JPEG blocks (the RAW data itself in some formats) are skipped.
  static long FindPreview(byte[] b) {
    long best = -1; long bestArea = 0;
    for (long i = 0; i + 4 < b.Length; i++) {
      if (b[i] != 0xFF || b[i + 1] != 0xD8 || b[i + 2] != 0xFF) continue;
      long p = i + 2;
      while (p + 9 < b.Length && b[p] == 0xFF) {
        int m = b[p + 1];
        if (m >= 0xC0 && m <= 0xC2) { long area = (long)U16(b, p + 5, false) * U16(b, p + 7, false); if (area > bestArea && b[p + 4] == 8) { bestArea = area; best = i; } break; }
        if (m == 0xDA || m == 0xD9 || m == 0xC3) break;
        p += 2 + U16(b, p + 2, false);
      }
    }
    return best;
  }

  // Saves the camera's own picture, upright and reduced. Returns its size, or an empty string if the file has none.
  public static string SavePreview(string file, string output, int max) {
    var b = File.ReadAllBytes(file); int o = Orientation(b); long at = FindPreview(b); if (at < 0) return "";
    using (var ms = new MemoryStream(b, (int)at, (int)(b.Length - at))) using (var im = Image.FromStream(ms, false, false)) {
      if (o == 3) im.RotateFlip(RotateFlipType.Rotate180FlipNone); else if (o == 6) im.RotateFlip(RotateFlipType.Rotate90FlipNone); else if (o == 8) im.RotateFlip(RotateFlipType.Rotate270FlipNone);
      double s = Math.Min(1, max / (double)Math.Max(im.Width, im.Height)); int w = (int)(im.Width * s), h = (int)(im.Height * s);
      using (var t = new Bitmap(w, h)) {
        using (var g = Graphics.FromImage(t)) { g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic; g.DrawImage(im, 0, 0, w, h); }
        t.Save(output, System.Drawing.Imaging.ImageFormat.Jpeg);
      }
      return w + "x" + h;
    }
  }
}
