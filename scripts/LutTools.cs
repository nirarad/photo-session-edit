using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;

// Statistical look extraction in OKLab, written as a standard .cube 3D LUT, plus LUT application.
public static class LutTools {
  static double ToLin(double c) { return c <= 0.04045 ? c / 12.92 : Math.Pow((c + 0.055) / 1.055, 2.4); }
  static double ToS(double c) { c = Math.Max(0, Math.Min(1, c)); return c <= 0.0031308 ? c * 12.92 : 1.055 * Math.Pow(c, 1 / 2.4) - 0.055; }
  static double Cb(double v) { return v < 0 ? -Math.Pow(-v, 1.0 / 3) : Math.Pow(v, 1.0 / 3); }

  static double[] RgbToLab(double r, double g, double b) {
    r = ToLin(r); g = ToLin(g); b = ToLin(b);
    double l = Cb(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    double m = Cb(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    double s = Cb(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return new[] { 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s };
  }
  static double[] LabToLinear(double L, double A, double B) {
    double l = L + 0.3963377774 * A + 0.2158037573 * B, m = L - 0.1055613458 * A - 0.0638541728 * B, s = L - 0.0894841775 * A - 1.2914855480 * B;
    l = l * l * l; m = m * m * m; s = s * s * s;
    return new[] { 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s };
  }
  // Out-of-gamut colors lose chroma instead of clipping per channel, which would shift their hue.
  static double[] LabToRgb(double L, double A, double B) {
    L = Math.Max(0, Math.Min(1, L)); double lo = 0, hi = 1; double[] c = LabToLinear(L, A, B);
    if (!InGamut(c)) {
      for (int i = 0; i < 14; i++) { double k = (lo + hi) / 2; if (InGamut(LabToLinear(L, A * k, B * k))) lo = k; else hi = k; }
      c = LabToLinear(L, A * lo, B * lo);
    }
    return new[] { ToS(c[0]), ToS(c[1]), ToS(c[2]) };
  }
  static bool InGamut(double[] c) { foreach (var v in c) if (v < -0.002 || v > 1.002) return false; return true; }

  static byte[] Pixels(string file, int max, out int w, out int h) {
    using (var im = Image.FromFile(file, true)) { // true = use the embedded color profile, for references in Display P3 or Adobe RGB
      foreach (int id in im.PropertyIdList) if (id == 274) {
        int o = im.GetPropertyItem(274).Value[0];
        if (o == 3) im.RotateFlip(RotateFlipType.Rotate180FlipNone); else if (o == 6) im.RotateFlip(RotateFlipType.Rotate90FlipNone); else if (o == 8) im.RotateFlip(RotateFlipType.Rotate270FlipNone);
      }
      double s = Math.Min(1, max / (double)Math.Max(im.Width, im.Height)); w = Math.Max(1, (int)(im.Width * s)); h = Math.Max(1, (int)(im.Height * s));
      using (var b = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
        using (var g = Graphics.FromImage(b)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(im, 0, 0, w, h); }
        var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
        var t = new byte[w * h * 3]; for (int y = 0; y < h; y++) Marshal.Copy(d.Scan0 + y * d.Stride, t, y * w * 3, w * 3);
        b.UnlockBits(d); return t;
      }
    }
  }

  // Skips near-black pixels and any excluded rectangles (fractions: left, top, right, bottom), e.g. app overlays on screenshots.
  static List<double[]> Samples(string[] files, double[][] exclude, double minL, int perImage, Random rnd) {
    var all = new List<double[]>();
    foreach (var f in files) {
      int w, h; var p = Pixels(f, 400, out w, out h); var one = new List<double[]>();
      for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
        double fx = (x + 0.5) / w, fy = (y + 0.5) / h; bool skip = false;
        if (exclude != null) foreach (var e in exclude) if (fx >= e[0] && fx <= e[2] && fy >= e[1] && fy <= e[3]) { skip = true; break; }
        if (skip) continue; int i = (y * w + x) * 3; var c = RgbToLab(p[i + 2] / 255.0, p[i + 1] / 255.0, p[i] / 255.0);
        if (c[0] >= minL) one.Add(c);
      }
      for (int k = 0; k < perImage && one.Count > 0; k++) all.Add(one[rnd.Next(one.Count)]);
    }
    return all;
  }
  static bool Warm(double[] c) { double h = Math.Atan2(c[2], c[1]) * 180 / Math.PI; if (h < 0) h += 360; return h > 325 || h < 150; }

  static double[][] Match(List<double[]> src, List<double[]> dst, Random rnd) {
    int n = src.Count; var cur = new double[n][]; var tgt = new double[n][];
    for (int i = 0; i < n; i++) { cur[i] = (double[])src[i].Clone(); tgt[i] = dst[rnd.Next(dst.Count)]; }
    for (int it = 0; it < 60; it++) {
      double z = rnd.NextDouble() * 2 - 1, a = rnd.NextDouble() * 2 * Math.PI, q = Math.Sqrt(1 - z * z), vx = q * Math.Cos(a), vy = q * Math.Sin(a);
      var ps = new double[n]; var pt = new double[n]; var ix = new int[n];
      for (int i = 0; i < n; i++) { ix[i] = i; ps[i] = cur[i][0] * vx + cur[i][1] * vy + cur[i][2] * z; pt[i] = tgt[i][0] * vx + tgt[i][1] * vy + tgt[i][2] * z; }
      var key = (double[])ps.Clone(); Array.Sort(key, ix); Array.Sort(pt);
      for (int i = 0; i < n; i++) { double d = (pt[i] - ps[ix[i]]) * 0.6; var c = cur[ix[i]]; c[0] += d * vx; c[1] += d * vy; c[2] += d * z; }
    }
    return cur;
  }

  public static string Build(string[] sources, string[] references, double[][] exclude, string cube, double colorStrength, double toneStrength, int size) {
    var rnd = new Random(7); const double minL = 0.16;
    var s = Samples(sources, null, minL, 500, rnd); var r = Samples(references, exclude, minL, 1500, rnd);
    var pts = new List<double[]>(); var mov = new List<double[]>(); string info = "";
    foreach (bool warm in new[] { true, false }) {
      var a = s.FindAll(c => Warm(c) == warm); var b = r.FindAll(c => Warm(c) == warm);
      info += (warm ? "warm" : "cool") + " source=" + a.Count + " reference=" + b.Count + "; ";
      if (a.Count < 50 || b.Count < 50) continue;
      var m = Match(a, b, rnd);
      for (int i = 0; i < a.Count; i++) { pts.Add(a[i]); mov.Add(new[] { m[i][0] - a[i][0], m[i][1] - a[i][1], m[i][2] - a[i][2] }); }
    }
    if (pts.Count == 0) throw new Exception("Not enough usable pixels to build a LUT.");
    var lut = new double[size * size * size][]; const double bw = 0.055;
    Parallel.For(0, size, bi => {
      for (int gi = 0; gi < size; gi++) for (int ri = 0; ri < size; ri++) {
        var c = RgbToLab(ri / (size - 1.0), gi / (size - 1.0), bi / (size - 1.0)); double best = 1e9; var dist = new double[pts.Count];
        for (int i = 0; i < pts.Count; i++) { double x = c[0] - pts[i][0], y = c[1] - pts[i][1], z = c[2] - pts[i][2]; double d = x * x * 0.5 + y * y + z * z; dist[i] = d; if (d < best) best = d; }
        double sw = 0, dl = 0, da = 0, db = 0;
        for (int i = 0; i < pts.Count; i++) { double e = (dist[i] - best) / (2 * bw * bw); if (e > 12) continue; double k = Math.Exp(-e); sw += k; dl += k * mov[i][0]; da += k * mov[i][1]; db += k * mov[i][2]; }
        double fade = Math.Exp(-best / (2 * 0.12 * 0.12)) * Math.Min(1, c[0] / 0.2); // no change far from real data, and black stays black
        double sL = toneStrength * fade / sw, sC = colorStrength * fade / sw;
        lut[(bi * size + gi) * size + ri] = LabToRgb(c[0] + dl * sL, c[1] + da * sC, c[2] + db * sC);
      }
    });
    var sb = new StringBuilder("TITLE \"Reference look\"\nLUT_3D_SIZE " + size + "\nDOMAIN_MIN 0.0 0.0 0.0\nDOMAIN_MAX 1.0 1.0 1.0\n");
    foreach (var v in lut) sb.AppendFormat(CultureInfo.InvariantCulture, "{0:0.000000} {1:0.000000} {2:0.000000}\n", v[0], v[1], v[2]);
    File.WriteAllText(cube, sb.ToString(), new UTF8Encoding(false)); return info;
  }

  // Median skin color in a box (fractions of the image as saved): lightness, chroma, hue in OKLCh. Ignores the darkest half and clipped pixels.
  // The last two pictures stay in memory, because many faces are measured in the same edit and its original.
  class Loaded { public string Key; public byte[] Data; public int W, H; }
  static Loaded[] recent = new Loaded[2];
  static Loaded Recent(string file) {
    string key = file + "|" + File.GetLastWriteTimeUtc(file).Ticks; foreach (var r in recent) if (r != null && r.Key == key) return r;
    var n = new Loaded { Key = key }; recent[1] = recent[0]; n.Data = Pixels(file, 3000, out n.W, out n.H); recent[0] = n; return n;
  }

  public static double[] Skin(string file, double[] box) {
    var q = Recent(file); int w = q.W, h = q.H; var p = q.Data; var all = new List<double[]>();
    for (int y = (int)(box[1] * h); y < Math.Min(h, box[3] * h); y++) for (int x = (int)(box[0] * w); x < Math.Min(w, box[2] * w); x++) {
      int i = (y * w + x) * 3; if (p[i] > 250 && p[i + 1] > 250 && p[i + 2] > 250) continue; all.Add(RgbToLab(p[i + 2] / 255.0, p[i + 1] / 255.0, p[i] / 255.0));
    }
    if (all.Count < 20) throw new Exception("Region is too small: " + file);
    all.Sort((a, b) => a[0].CompareTo(b[0])); all = all.GetRange(all.Count / 2, all.Count - all.Count / 2);
    Func<int, double> med = k => { var v = all.ConvertAll(c => c[k]); v.Sort(); return v[v.Count / 2]; };
    double A = med(1), B = med(2), H = Math.Atan2(B, A) * 180 / Math.PI; return new[] { med(0), Math.Sqrt(A * A + B * B), H < 0 ? H + 360 : H };
  }

  static float[] Load(string cube, out int n) {
    n = 0; var v = new List<float>();
    foreach (var raw in File.ReadLines(cube)) {
      var t = raw.Trim(); if (t.StartsWith("LUT_3D_SIZE")) { n = int.Parse(t.Substring(11)); continue; }
      if (t.Length == 0 || !(char.IsDigit(t[0]) || t[0] == '-' || t[0] == '.')) continue;
      foreach (var q in t.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries)) v.Add(float.Parse(q, CultureInfo.InvariantCulture));
    }
    if (n < 2 || v.Count != n * n * n * 3) throw new Exception("Not a valid 3D .cube file: " + cube); return v.ToArray();
  }
  static void Look(float[] t, int n, float r, float g, float b, float[] o) {
    r *= n - 1; g *= n - 1; b *= n - 1; int ri = Math.Min((int)r, n - 2), gi = Math.Min((int)g, n - 2), bi = Math.Min((int)b, n - 2); float fr = r - ri, fg = g - gi, fb = b - bi;
    for (int c = 0; c < 3; c++) {
      float s = 0;
      for (int k = 0; k < 8; k++) { int x = k & 1, y = (k >> 1) & 1, z = k >> 2; s += (x == 1 ? fr : 1 - fr) * (y == 1 ? fg : 1 - fg) * (z == 1 ? fb : 1 - fb) * t[(((bi + z) * n + gi + y) * n + ri + x) * 3 + c]; }
      o[c] = s;
    }
  }

  // Self-check of a LUT, without photos. Returns readable lines, problems start with "PROBLEM".
  public static string[] Check(string cube) {
    int n; var t = Load(cube, out n); var o = new float[3]; var r = new List<string>(); double last = -1, back = 0, tint = 0, jump = 0; double[] prev = null;
    for (int i = 0; i <= 255; i++) {
      float v = i / 255f; Look(t, n, v, v, v, o); var c = RgbToLab(o[0], o[1], o[2]);
      if (c[0] < last) back = Math.Max(back, last - c[0]); last = Math.Max(last, c[0]); tint = Math.Max(tint, Math.Sqrt(c[1] * c[1] + c[2] * c[2]));
      if (prev != null) jump = Math.Max(jump, Math.Sqrt((c[0] - prev[0]) * (c[0] - prev[0]) + (c[1] - prev[1]) * (c[1] - prev[1]) + (c[2] - prev[2]) * (c[2] - prev[2])) - (RgbToLab(v, v, v)[0] - RgbToLab(v - 1 / 255.0, v - 1 / 255.0, v - 1 / 255.0)[0])); prev = c;
    }
    r.Add((back > 0.004 ? "PROBLEM " : "") + "gray ramp goes back by " + back.ToString("0.000", CultureInfo.InvariantCulture) + " (over 0.004 = tones swap, lower ToneStrength)");
    r.Add((jump > 0.02 ? "PROBLEM " : "") + "largest extra step between neighboring grays " + jump.ToString("0.000", CultureInfo.InvariantCulture) + " (over 0.02 = banding risk)");
    r.Add((tint > 0.06 ? "PROBLEM " : "") + "strongest tint on neutral gray " + tint.ToString("0.000", CultureInfo.InvariantCulture) + " (over 0.06 = white and gray objects take on a color)");
    // Typical light, medium and deep skin in neutral light. A look may warm or cool them together, but not turn them green or violet.
    var skin = new[] { new[] { 244, 208, 187 }, new[] { 224, 172, 145 }, new[] { 198, 134, 102 }, new[] { 141, 85, 60 }, new[] { 92, 56, 41 } }; string[] names = { "very light", "light", "medium", "brown", "deep" };
    for (int i = 0; i < skin.Length; i++) {
      var a = RgbToLab(skin[i][0] / 255.0, skin[i][1] / 255.0, skin[i][2] / 255.0); Look(t, n, skin[i][0] / 255f, skin[i][1] / 255f, skin[i][2] / 255f, o); var b = RgbToLab(o[0], o[1], o[2]);
      double h = Math.Atan2(b[2], b[1]) * 180 / Math.PI, ch = Math.Sqrt(b[1] * b[1] + b[2] * b[2]) / Math.Sqrt(a[1] * a[1] + a[2] * a[2]); if (h < 0) h += 360; bool bad = h > 85 && h < 340 || ch < 0.4 || ch > 1.7;
      r.Add((bad ? "PROBLEM " : "") + names[i] + " skin: hue " + h.ToString("0", CultureInfo.InvariantCulture) + " (natural 30-75), color strength x" + ch.ToString("0.00", CultureInfo.InvariantCulture) + ", lightness " + (b[0] - a[0]).ToString("+0.00;-0.00", CultureInfo.InvariantCulture));
    }
    return r.ToArray();
  }

  // Quick look at a LUT on a reduced copy. Not for final output.
  public static void Preview(string input, string cube, string output, int max) {
    int n, w, h; var t = Load(cube, out n); var p = Pixels(input, max, out w, out h); var o = new float[3];
    for (int i = 0; i < p.Length; i += 3) { Look(t, n, p[i + 2] / 255f, p[i + 1] / 255f, p[i] / 255f, o); for (int c = 0; c < 3; c++) p[i + 2 - c] = (byte)(o[c] * 255 + 0.5f); }
    using (var b = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
      var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
      for (int y = 0; y < h; y++) Marshal.Copy(p, y * w * 3, d.Scan0 + y * d.Stride, w * 3); b.UnlockBits(d); b.Save(output, ImageFormat.Jpeg);
    }
  }

  // Applies the LUT inside an uncompressed 16-bit RGB TIFF. Only pixel values change, so metadata and the ICC profile stay.
  // strength 0 to 1 blends between the untouched picture and the full LUT, like the opacity of a layer.
  public static void ApplyTiff(string tif, string cube, double strength) {
    float mix = (float)Math.Max(0, Math.Min(1, strength));
    int n; var t = Load(cube, out n); var f = File.ReadAllBytes(tif); bool le = f[0] == 'I';
    Func<long, int, long> rd = (p, c) => { long v = 0; for (int i = 0; i < c; i++) v |= (long)f[p + (le ? i : c - 1 - i)] << (8 * i); return v; };
    long ifd = rd(4, 4); int cnt = (int)rd(ifd, 2); var tags = new Dictionary<int, long[]>();
    for (int i = 0; i < cnt; i++) {
      long e = ifd + 2 + i * 12; int id = (int)rd(e, 2), type = (int)rd(e + 2, 2); long num = rd(e + 4, 4); int sz = type == 3 ? 2 : type == 4 ? 4 : 0;
      if (sz == 0 || (id != 258 && id != 259 && id != 273 && id != 277 && id != 279 && id != 284)) continue;
      long at = num * sz <= 4 ? e + 8 : rd(e + 8, 4); var a = new long[num]; for (int k = 0; k < num; k++) a[k] = rd(at + k * sz, sz); tags[id] = a;
    }
    if (tags[258][0] != 16 || tags[259][0] != 1 || tags[277][0] != 3 || (tags.ContainsKey(284) && tags[284][0] != 1)) throw new Exception("Expected an uncompressed, interleaved 16-bit RGB TIFF.");
    int lo = le ? 0 : 1, hi = 1 - lo;
    for (int s = 0; s < tags[273].Length; s++) {
      long start = tags[273][s]; int px = (int)(tags[279][s] / 6);
      Parallel.For(0, (px + 65535) / 65536, k => {
        var o = new float[3]; int end = Math.Min(px, (k + 1) * 65536);
        for (int i = k * 65536; i < end; i++) {
          long p = start + (long)i * 6;
          Look(t, n, (f[p + lo] | f[p + hi] << 8) / 65535f, (f[p + 2 + lo] | f[p + 2 + hi] << 8) / 65535f, (f[p + 4 + lo] | f[p + 4 + hi] << 8) / 65535f, o);
          for (int c = 0; c < 3; c++) { float was = (f[p + c * 2 + lo] | f[p + c * 2 + hi] << 8) / 65535f; int v = (int)((was + mix * (Math.Max(0f, Math.Min(1f, o[c])) - was)) * 65535 + 0.5f); f[p + c * 2 + lo] = (byte)v; f[p + c * 2 + hi] = (byte)(v >> 8); }
        }
      });
    }
    File.WriteAllBytes(tif, f);
  }
}
