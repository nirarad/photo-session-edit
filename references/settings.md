# Settings file

```json
{
  "base": { "Highlights2012": -25, "Shadows2012": 12 },
  "photos": {
    "IMG_0001": {
      "Exposure2012": 0.4,
      "crop": [0.05, 0.02, 0.95, 0.92],
      "level": -1.8,
      "keep": [[0.1, 0.15, 0.9, 0.9]],
      "masks": [
        { "name": "Face", "cx": 0.5, "cy": 0.35, "rx": 0.06, "ry": 0.09, "feather": 45, "lumMin": 0.6, "Exposure2012": 0.15, "Temperature": 30 },
        { "name": "Sky", "type": "linear", "from": [0.5, 0], "to": [0.5, 0.45], "lumMin": 0.5, "Highlights2012": -30, "Dehaze": 8 }
      ],
      "note": "free text, ignored"
    }
  }
}
```

- `base` applies to every photo. A photo's own value wins. Photo names have no file extension.
- Any Camera Raw setting works by its internal name, in slider units: `Exposure2012` (stops), `Contrast2012`, `Highlights2012`, `Shadows2012`, `Whites2012`, `Blacks2012`, `Texture`, `Clarity2012`, `Dehaze`, `Vibrance`, `Saturation`, `Sharpness`, `LuminanceSmoothing`, `ColorNoiseReduction`, `HueAdjustmentBlue`, `SaturationAdjustmentGreen`, `LuminanceAdjustmentOrange` and so on. For a fixed white balance set `Temperature` (Kelvin) and `Tint` together. Each render prints the values in use. A tone curve is a list: `"ToneCurvePV2012": ["0, 0", "64, 58", "255, 255"]`.
- For JPEG and TIFF sources, white balance is relative: use `IncrementalTemperature` and `IncrementalTint` (-100 to 100). The render refuses the RAW names there.
- A misspelled name is refused with a suggestion. An unknown one gives a warning: Camera Raw would silently ignore it.
- **All positions are fractions of the full upright photo, before crop and level.** Boxes are left, top, right, bottom.
- `level` is the measured tilt in degrees. Positive = the scene leans clockwise. The script turns it back.
- `keep` are boxes that must stay visible. The level is reduced until they fit, and a crop that cuts one is refused. A side at the very edge of the photo (0 or 1) was already cut by the camera, so it may move in by up to 5%.

## Masks

| Field | Meaning |
|---|---|
| `cx`, `cy`, `rx`, `ry`, `feather` | Soft ellipse: center, radius, softness 0 to 100 (default 70) |
| `type: "linear"`, `from`, `to` | Full effect at and beyond `from`, none at and beyond `to` |
| `lumMin`, `lumMax`, `lumFeather` | Limits either shape to tones between these values, 0 to 1 |
| Slider names | `Exposure2012`, `Contrast2012`, `Highlights2012`, `Shadows2012`, `Whites2012`, `Blacks2012`, `Clarity2012`, `Dehaze`, `Texture`, `Saturation`, `Temperature`, `Tint`, in slider units (exposure in stops, the others -100 to 100) |

**Finding `lumMin`.** Camera Raw counts tones much brighter than they look: a dark blue wall can still react at 0.55. Start at 0.6 to 0.65 for skin against a dark or colored background. Render small, look at `halo-map.ps1`, and raise it in steps of 0.05 until the background is black on the map. If the skin stops reacting first, go back one step and make the ellipse smaller.

Masks are stored in the RAW copy's settings, so the user can open and adjust them in Camera Raw.
