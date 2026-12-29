using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;

// Finds the tilt of straight lines. Positive tilt = the scene leans clockwise in the photo.
public static class LevelTools {
  static float[] Gray(string file, int max, out int w, out int h) {
    using (var im = Image.FromFile(file)) {
      foreach (int id in im.PropertyIdList) if (id == 274) { int o = im.GetPropertyItem(274).Value[0]; if (o == 3) im.RotateFlip(RotateFlipType.Rotate180FlipNone); else if (o == 6) im.RotateFlip(RotateFlipType.Rotate90FlipNone); else if (o == 8) im.RotateFlip(RotateFlipType.Rotate270FlipNone); }
      double s = Math.Min(1, max / (double)Math.Max(im.Width, im.Height)); w = (int)(im.Width * s); h = (int)(im.Height * s);
      using (var b = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
        using (var g = Graphics.FromImage(b)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(im, 0, 0, w, h); }
        var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb); var row = new byte[w * 3]; var r = new float[w * h];
        // Log-like curve, so faint lines in dark areas count too.
        for (int y = 0; y < h; y++) { Marshal.Copy(d.Scan0 + y * d.Stride, row, 0, w * 3); for (int x = 0; x < w; x++) r[y * w + x] = (float)Math.Sqrt((row[x * 3] + row[x * 3 + 1] + row[x * 3 + 2]) / 765.0); }
        b.UnlockBits(d); return r;
      }
    }
  }
  // Returns tilt, confidence (peak score / median score) for edges in one part of the photo.
  static double[] Find(float[] g, int w, int h, bool vertical, double x0, double x1) {
    var px = new List<double>(); var py = new List<double>(); var pm = new List<double>();
    // The outer 1.5% is skipped: resizing fades the border, which looks like a perfectly level line.
    int m = Math.Max(4, (int)(0.015 * Math.Max(w, h))); var rnd = new Random(3);
    for (int y = m; y < h - m; y++) for (int x = Math.Max(m, (int)(x0 * w)); x < Math.Min(w - m, (int)(x1 * w)); x++) {
      int i = y * w + x; double gx = g[i + 1 - w] + 2 * g[i + 1] + g[i + 1 + w] - g[i - 1 - w] - 2 * g[i - 1] - g[i - 1 + w], gy = g[i + w - 1] + 2 * g[i + w] + g[i + w + 1] - g[i - w - 1] - 2 * g[i - w] - g[i - w + 1];
      double a = vertical ? Math.Abs(gx) : Math.Abs(gy), b = vertical ? Math.Abs(gy) : Math.Abs(gx);
      if (a < 0.06 || b > a * 0.25) continue; px.Add((vertical ? x : y) + rnd.NextDouble() - 0.5); py.Add(vertical ? y - h / 2.0 : x - w / 2.0); pm.Add(Math.Min(a, 0.4));
    }
    if (px.Count < 200) return new[] { 0.0, 0.0 };
    int n = Math.Max(w, h) + 800; var sc = new double[161];
    for (int k = 0; k <= 160; k++) {
      double t = Math.Tan((k - 80) * 0.1 * Math.PI / 180) * (vertical ? 1 : -1); var hist = new double[n];
      for (int i = 0; i < px.Count; i++) { double u = px[i] + py[i] * t + 400; int q = (int)u; if (u >= 0 && q < n - 1) { hist[q] += pm[i] * (q + 1 - u); hist[q + 1] += pm[i] * (u - q); } }
      for (int i = 2; i < n; i++) sc[k] += (hist[i] - hist[i - 2]) * (hist[i] - hist[i - 2]);
    }
    var sm = new double[161]; for (int k = 0; k <= 160; k++) { double s = 0; int c = 0; for (int j = -2; j <= 2; j++) if (k + j >= 0 && k + j <= 160) { s += sc[k + j]; c++; } sm[k] = s / c; }
    int best = Array.IndexOf(sm, sm.Max()); var o = sm.OrderBy(v => v).ToArray(); return new[] { Math.Round((best - 80) * 0.1, 1), Math.Round(sm[best] / o[80], 2) };
  }
  // vertical left, center, right, then horizontal over the full width: tilt and confidence for each.
  public static double[] Measure(string file) {
    int w, h; var g = Gray(file, 1400, out w, out h); var r = new List<double>();
    r.AddRange(Find(g, w, h, true, 0, 0.36)); r.AddRange(Find(g, w, h, true, 0.32, 0.68)); r.AddRange(Find(g, w, h, true, 0.64, 1)); r.AddRange(Find(g, w, h, false, 0, 1)); return r.ToArray();
  }
}
