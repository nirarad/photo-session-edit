# The look and the LUT

The LUT carries the shared look: background hue, shadows, highlights, overall color. It is a statistical match between your neutral renders and the references, with warm and cool tones matched separately. It is not a copy, and it cannot fix one person's skin. Masks do that.

## Build it

```powershell
& <skill>\scripts\extract-lut.ps1 -SourceRenders <work>\neutral -References <refs> -OutCube <work>\look.cube -PreviewDir <work>\lut-preview
```

- **Sources**: 6 to 12 neutral renders that cover the session's light. Never edited photos.
- **References**: use only those that share the wanted look. One outlier pulls everything. If the user has two looks in mind, build two LUTs.
- `-Exclude '0,0,1,0.08'` ignores a strip in every reference: screenshot bars, captions, black borders. References with different borders need cropping to clean copies first.
- Start with `-ColorStrength 0.7 -ToneStrength 0.35`. Use 0.4 to 0.5 color if the references show a very different scene, or if the user wants only the mood. Raise tone only if the references have clearly different contrast.
- Add `-Skin 'PHOTO:Person:left,top,right,bottom'` for each main person, with a box on lit skin. The general report knows only skin in neutral light. This one shows what the LUT does to these people in this light.
- The report must have no `PROBLEM` line. Lower `ToneStrength` for swapped tones, `ColorStrength` for tinted grays or odd skin. If colored light on a real face gets stronger and the background needs the LUT, keep the LUT and plan a skin mask.

## Judge it

`contact-sheet.ps1 -Folders <neutral>,<lut-preview>` next to the references. Ask:

1. Do shadows, midtones and highlights move the way the references do?
2. Do white shirts, gray walls, blue and black clothes, wood, metal and leaves still look like themselves?
3. Is skin at least as good as before? If skin gets worse while the background improves, lower the strength.
4. Is it a mood from the references, or are blocks of one color showing?

A small, clean effect is better than a strong one. Exposure, contrast and saturation still come from `settings.json`.

## Good to know

- One photo gets too much of the look: give it a lower `lutStrength` in `settings.json`. Rebuild the LUT only if it is wrong for most photos.
- The LUT is applied to 16-bit data after Camera Raw. It is not stored in the RAW settings, so a RAW copy opened by hand looks different. Tell the user, and deliver the `.cube` with the photos. It also works in Photoshop (Color Lookup), Premiere Pro, DaVinci Resolve and similar programs, on sRGB pictures.
- Different light within one session (day and night, indoor and outdoor) often needs one LUT per group.
- With one reference only, keep `ColorStrength` at 0.5 or less.
