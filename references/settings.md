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
        { "name": "Sky", "type": "linear", "from": [0.5, 0], "to": [0.5, 0.45], "lumMin": 0.5, "amount": 0.7, "Highlights2012": -30, "Dehaze": 8 }
      ],
      "lutStrength": 0.6,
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

- `lutStrength` (0 to 1, default 1) blends the LUT like the opacity of a layer. In `base` it counts for every photo, in a photo only for that one. Use it when the LUT is right for the set but too strong for one photo, instead of building a new LUT.

## Changing many photos

Write the changes as a table and run `edit-settings.ps1`. It checks every row first and writes all or nothing:

```
Photo,Mask,Setting,Action,Value
base,,Shadows2012,add,-5
IMG_0001,,Exposure2012,add,0.2
IMG_0001,Face,amount,set,0.6
```

A reviewer can answer in the same columns. Crops, levels and new masks are still written in the JSON.

## Masks

| Field | Meaning |
|---|---|
| `amount` | Strength of the whole mask, 0 to 1 (default 1). Multiplies every slider in it. Lower this first when a mask looks artificial, before you change single sliders |
| `cx`, `cy`, `rx`, `ry`, `feather` | Soft ellipse: center, radius, softness 0 to 100 (default 70). The soft edge goes past the ellipse: a weak effect reaches about 1.4 times the radius |
| `type: "linear"`, `from`, `to` | Full effect at and beyond `from`, none at and beyond `to` |
| `lumMin`, `lumMax`, `lumFeather` | Limits either shape to tones between these values, 0 to 1 |
| Slider names | `Exposure2012`, `Contrast2012`, `Highlights2012`, `Shadows2012`, `Whites2012`, `Blacks2012`, `Clarity2012`, `Dehaze`, `Texture`, `Saturation`, `Temperature`, `Tint`, in slider units (exposure in stops, the others -100 to 100) |

**Finding `lumMin`.** Camera Raw counts tones much brighter than they look: a dark blue wall can still react at 0.55. Start at 0.6 to 0.65 for skin against a dark or colored background. Render small, look at `halo-map.ps1`, and raise it in steps of 0.05 until the background is black on the map. If the skin stops reacting first, go back one step and make the ellipse smaller.

**Finding the mask that causes a fault.** Render into another folder with `-SkipMask <name>`, and compare it with the full render through `halo-map.ps1`: the map then shows only what that one mask does. If the photo is better without it, lower its `amount` or delete it. Give every mask in a photo its own name.

Masks are stored in the RAW copy's settings, so the user can open and adjust them in Camera Raw.

## PSD files

Only when the user asked for them: `render.ps1 -Psd` writes `<name>.psd` beside each JPEG, in 16 bit and sRGB. From bottom to top:

1. `Edit before the LUT`, or `Edit` if there is no LUT
2. `LUT (opacity = strength)`: lower the opacity for less of the look
3. `Finished edit without local masks (hidden)`, if the photo has masks: show it, or paint it in with a layer mask where a local correction is too strong

What is visible when the file opens matches the JPEG. These are pixel layers. Camera Raw sliders and masks stay adjustable only in the RAW copy, and crop and level are already applied. Effects and generative fill are not in this PSD.

Tell the user that the files are large: about 18 MB per megapixel with all three layers before compression. Photos with masks also take about twice as long to render. Use `-Only` if only some photos need one. A later render without `-Psd` does not update the PSD, and `publish.ps1 -Psd` then refuses the old one.
