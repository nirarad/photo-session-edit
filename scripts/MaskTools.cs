using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.Linq;

// Works on black and white masks. White = selected.
public static class MaskTools {
  static Bitmap Small(string file, int max) {
    using (var im = Image.FromFile(file)) {
      double s = Math.Min(1, max / (double)Math.Max(im.Width, im.Height)); var b = new Bitmap(Math.Max(1, (int)(im.Width * s)), Math.Max(1, (int)(im.Height * s)), PixelFormat.Format24bppRgb);
      using (var g = Graphics.FromImage(b)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(im, new Rectangle(0, 0, b.Width, b.Height), 0, 0, im.Width, im.Height, GraphicsUnit.Pixel); } return b;
    }
  }

  // First line: share of the photo and overall box. Then one line per separate part, largest first. Boxes are left,top,right,bottom fractions.
  public static string[] Describe(string mask) {
    using (var b = Small(mask, 480)) {
      int w = b.Width, h = b.Height; var on = new bool[w * h]; for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) on[y * w + x] = b.GetPixel(x, y).R > 127;
      var seen = new bool[w * h]; var parts = new List<int[]>();
      for (int i = 0; i < on.Length; i++) {
        if (!on[i] || seen[i]) continue; var q = new Stack<int>(); q.Push(i); seen[i] = true; int x0 = w, y0 = h, x1 = 0, y1 = 0, n = 0;
        while (q.Count > 0) { int p = q.Pop(), x = p % w, y = p / w; n++; x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); y0 = Math.Min(y0, y); y1 = Math.Max(y1, y);
          for (int k = 0; k < 4; k++) { int xx = x + (k == 0 ? 1 : k == 1 ? -1 : 0), yy = y + (k == 2 ? 1 : k == 3 ? -1 : 0); if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue; int z = yy * w + xx; if (on[z] && !seen[z]) { seen[z] = true; q.Push(z); } } }
        parts.Add(new[] { n, x0, y0, x1 + 1, y1 + 1 });
      }
      parts = parts.Where(p => p[0] >= 0.0015 * w * h).OrderByDescending(p => p[0]).ToList(); if (parts.Count == 0) return new[] { "nothing selected" };
      Func<int[], string> box = p => string.Format(CultureInfo.InvariantCulture, "{0:0.0}% at {1:0.000},{2:0.000},{3:0.000},{4:0.000}", 100.0 * p[0] / (w * h), p[1] / (double)w, p[2] / (double)h, p[3] / (double)w, p[4] / (double)h);
      var all = new[] { parts.Sum(p => p[0]), parts.Min(p => p[1]), parts.Min(p => p[2]), parts.Max(p => p[3]), parts.Max(p => p[4]) };
      return new[] { box(all) }.Concat(parts.Count > 1 ? parts.Take(8).Select((p, i) => "part " + (i + 1) + ": " + box(p)) : new string[0]).ToArray();
    }
  }

  // Review picture: everything outside the mask is darkened and tinted, so missing hands or objects stand out.
  public static void Overlay(string photo, string mask, string output, int max) {
    using (var a = Small(photo, max)) using (var m = Small(mask, max)) {
      if (Math.Abs(a.Width - m.Width) > 1 || Math.Abs(a.Height - m.Height) > 1) throw new Exception("The mask does not have the shape of the photo.");
      for (int y = 0; y < Math.Min(a.Height, m.Height); y++) for (int x = 0; x < Math.Min(a.Width, m.Width); x++) { double k = m.GetPixel(x, y).R / 255.0; var c = a.GetPixel(x, y); double r = c.R * 0.35 + 110, g = c.G * 0.35, b = c.B * 0.35; a.SetPixel(x, y, Color.FromArgb((int)(c.R * k + r * (1 - k)), (int)(c.G * k + g * (1 - k)), (int)(c.B * k + b * (1 - k)))); }
      a.Save(output, ImageFormat.Jpeg);
    }
  }

  // Paints polygons into a mask. Each shape: x,y pairs as fractions. Edges get about two pixels of softness.
  public static void Paint(string input, string output, double[][] add, double[][] remove) {
    using (var im = Image.FromFile(input)) using (var b = new Bitmap(im.Width, im.Height, PixelFormat.Format24bppRgb)) {
      using (var g = Graphics.FromImage(b)) {
        g.DrawImage(im, new Rectangle(0, 0, b.Width, b.Height), 0, 0, im.Width, im.Height, GraphicsUnit.Pixel); g.SmoothingMode = SmoothingMode.AntiAlias;
        for (int k = 0; k < 2; k++) foreach (var s in k == 0 ? add : remove) {
          var p = new PointF[s.Length / 2]; for (int i = 0; i < p.Length; i++) p[i] = new PointF((float)(s[2 * i] * b.Width), (float)(s[2 * i + 1] * b.Height));
          using (var br = new SolidBrush(k == 0 ? Color.White : Color.Black)) g.FillPolygon(br, p); using (var pen = new Pen(k == 0 ? Color.FromArgb(128, Color.White) : Color.FromArgb(128, Color.Black), 2)) g.DrawPolygon(pen, p);
        }
      }
      b.Save(output, ImageFormat.Png);
    }
  }
}
