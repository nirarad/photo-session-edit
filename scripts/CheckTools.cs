using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

// Measurements that find problems before anyone has to look at the pictures.
public static class CheckTools {
  public static byte[] Pixels(string file, int max, out int w, out int h) {
    using (var im = Image.FromFile(file)) {
      foreach (int id in im.PropertyIdList) if (id == 274) { int o = im.GetPropertyItem(274).Value[0]; if (o == 3) im.RotateFlip(RotateFlipType.Rotate180FlipNone); else if (o == 6) im.RotateFlip(RotateFlipType.Rotate90FlipNone); else if (o == 8) im.RotateFlip(RotateFlipType.Rotate270FlipNone); }
      double s = max <= 0 ? 1 : Math.Min(1, max / (double)Math.Max(im.Width, im.Height)); w = Math.Max(1, (int)(im.Width * s)); h = Math.Max(1, (int)(im.Height * s));
      using (var b = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
        using (var g = Graphics.FromImage(b)) { if (s < 1) g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(im, new Rectangle(0, 0, w, h), 0, 0, im.Width, im.Height, GraphicsUnit.Pixel); }
        var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb); var t = new byte[w * h * 3];
        for (int y = 0; y < h; y++) Marshal.Copy(d.Scan0 + y * d.Stride, t, y * w * 3, w * 3); b.UnlockBits(d); return t;
      }
    }
  }

  // Brightness only, one byte per pixel, for the face detector.
  public static byte[] Gray(string file, int max, out int w, out int h) {
    var p = Pixels(file, max, out w, out h); var g = new byte[w * h]; for (int i = 0; i < g.Length; i++) g[i] = (byte)((p[i * 3] * 29 + p[i * 3 + 1] * 150 + p[i * 3 + 2] * 77) >> 8); return g;
  }

  // mean lightness 0-100, contrast (spread of lightness), mean color strength, percent blown, percent crushed, warm minus cool,
  // then for comparing with the original: middle tone 0-255, bright tone 0-255 (97% of the picture is darker), percent near white
  public static double[] Stats(string file) {
    int w, h; var p = Pixels(file, 700, out w, out h); int n = w * h; double s = 0, s2 = 0, c = 0, wm = 0; int hi = 0, lo = 0, nearWhite = 0; var tones = new int[256];
    for (int i = 0; i < p.Length; i += 3) {
      double b = p[i], g = p[i + 1], r = p[i + 2], l = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 2.55; s += l; s2 += l * l; c += (Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b))) / 2.55; wm += (r - b) / 2.55;
      tones[Math.Min(255, (int)(l * 2.55 + 0.5))]++; if (r >= 247 && g >= 247 && b >= 247) nearWhite++;
      if (r >= 254 && g >= 254 && b >= 254) hi++; if (r <= 2 && g <= 2 && b <= 2) lo++;
    }
    s /= n; return new[] { s, Math.Sqrt(Math.Max(0, s2 / n - s * s)), c / n, 100.0 * hi / n, 100.0 * lo / n, wm / n, Tone(tones, n, 0.5), Tone(tones, n, 0.97), 100.0 * nearWhite / n };
  }
  static double Tone(int[] tones, int n, double share) { long c = 0; for (int i = 0; i < 256; i++) { c += tones[i]; if (c >= share * n) return i; } return 255; }

  // Looks for changes place by place, outside the black part of the mask. An average over the whole picture hides a small spot or a slightly brighter wall.
  // Returns the number of changed squares, then the strongest one: average change 0-255, percent of pixels over "limit", and its box in pixels.
  public static double[] Places(string before, string after, string mask, int limit) {
    const int size = 32; int w, h, w2, h2, w3, h3; var a = Pixels(before, 0, out w, out h); var b = Pixels(after, 0, out w2, out h2); var m = Pixels(mask, 0, out w3, out h3);
    if (w != w2 || h != h2 || w != w3 || h != h3) throw new Exception("The pictures differ in size.");
    int found = 0; double worst = 0; var best = new double[7]; var key = new object();
    Parallel.For(0, (h + size - 1) / size, ty => {
      for (int x0 = 0; x0 < w; x0 += size) {
        int y0 = ty * size, x1 = Math.Min(w, x0 + size), y1 = Math.Min(h, y0 + size), n = 0, over = 0; var sum = new double[3];
        for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) {
          int i = (y * w + x) * 3; if (m[i] < 250) continue; n++; int top = 0;
          for (int c = 0; c < 3; c++) { int d = b[i + c] - a[i + c]; sum[c] += d; top = Math.Max(top, Math.Abs(d)); }
          if (top > limit) over++;
        }
        if (n < 64) continue;
        // Saving a JPEG again moves single pixels up and down, but not the average of a square.
        double mean = Math.Max(Math.Abs(sum[0]), Math.Max(Math.Abs(sum[1]), Math.Abs(sum[2]))) / n, share = 100.0 * over / n, rank = Math.Max(mean / 0.75, share / 5);
        if (rank > 1) lock (key) { found++; if (rank > worst) { worst = rank; best = new double[] { 0, mean, share, x0, y0, x1, y1 }; } }
      }
    });
    best[0] = found; return best;
  }

  // Difference inside the white (inside = true) or black part of a mask: average, largest, percent of pixels over "limit".
  public static double[] Difference(string before, string after, string mask, bool inside, int limit) {
    int w, h, w2, h2, w3 = 0, h3 = 0; var a = Pixels(before, 0, out w, out h); var b = Pixels(after, 0, out w2, out h2); if (w != w2 || h != h2) throw new Exception("The two pictures differ in size: " + w + "x" + h + " and " + w2 + "x" + h2);
    byte[] m = mask == null ? null : Pixels(mask, 0, out w3, out h3); if (m != null && (w3 != w || h3 != h)) throw new Exception("The mask does not have the size of the picture.");
    var sum = new double[h]; var cnt = new long[h]; var top = new int[h]; var over = new long[h];
    Parallel.For(0, h, y => { for (int x = 0; x < w; x++) { int i = (y * w + x) * 3; if (m != null && (inside ? m[i] < 250 : m[i] > 5)) continue; int d = Math.Max(Math.Abs(a[i] - b[i]), Math.Max(Math.Abs(a[i + 1] - b[i + 1]), Math.Abs(a[i + 2] - b[i + 2]))); sum[y] += d; cnt[y]++; if (d > top[y]) top[y] = d; if (d > limit) over[y]++; } });
    double s = 0; long c = 0, o = 0; int t = 0; for (int y = 0; y < h; y++) { s += sum[y]; c += cnt[y]; o += over[y]; if (top[y] > t) t = top[y]; } if (c == 0) throw new Exception("The mask leaves nothing to compare."); return new[] { s / c, t, 100.0 * o / c };
  }

  // Three panels: without masks, with masks, and the difference x4.
  public static void HaloRow(Graphics g, int y, string plain, string masked, double[] box, int cell) {
    using (var a = Cut(plain, box, cell)) using (var c = Cut(masked, box, cell)) using (var d = new Bitmap(a.Width, a.Height)) {
      for (int j = 0; j < a.Height; j++) for (int i = 0; i < a.Width; i++) { var p = a.GetPixel(i, j); var q = c.GetPixel(i, j); d.SetPixel(i, j, Color.FromArgb(Math.Min(255, 4 * Math.Abs(p.R - q.R)), Math.Min(255, 4 * Math.Abs(p.G - q.G)), Math.Min(255, 4 * Math.Abs(p.B - q.B)))); }
      g.DrawImage(a, 0, y, a.Width, a.Height); g.DrawImage(c, cell + 6, y, a.Width, a.Height); g.DrawImage(d, 2 * (cell + 6), y, a.Width, a.Height);
    }
  }
  static Bitmap Cut(string file, double[] q, int cell) {
    using (var im = Image.FromFile(file)) {
      double w = (q[2] - q[0]) * im.Width, h = (q[3] - q[1]) * im.Height, z = cell / Math.Max(w, h); var o = new Bitmap((int)(w * z), (int)(h * z));
      using (var g = Graphics.FromImage(o)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(im, new RectangleF(0, 0, o.Width, o.Height), new RectangleF((float)(q[0] * im.Width), (float)(q[1] * im.Height), (float)w, (float)h), GraphicsUnit.Pixel); }
      return o;
    }
  }
}
