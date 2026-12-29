# Background light effects

Only when the user asks. They change the background, never people or objects. Work on copies of finished edits, in a separate folder, with the same file names. Start with one photo and get approval, even if the color edit is already approved.

## Steps

1. **Mask.** `select-subject.ps1` on the **finished edits**, because crop and size must match. View the overlay at large size. Subject selection often misses instruments, furniture, laptops, stands, hair and gaps between arms and body. Add or remove areas with `edit-mask.ps1`, and check at 100%. White is protected.
2. **Plan** each photo: where the light could really come from, which part of the background stays dark, and whether haze helps this photo. In a set, about half the photos with haze is usually enough. Vary the light between photos.
3. **Try** with `apply-effects.ps1 -Draft` (quarter size, seconds). Then full size. The script reports whether protected areas stayed unchanged.
4. Check 100% zooms along every edge between subject and background, then the effects review in [review.md](review.md).

## Settings

```json
{ "photos": { "IMG_0001": {
  "groundLine": [[0, 0.62], [0.5, 0.60], [1, 0.63]],
  "light": { "minimum": 0.2, "groundKeep": 0.6, "pools": [ { "x": 0.7, "y": 0.2, "rx": 0.13, "ry": 0.35, "angle": 15, "strength": 0.9 } ] },
  "haze": { "amount": 0.8, "wisps": 1.0, "ground": 1.5, "dim": 0.15, "bottom": [0.5, 0.7], "seed": 5 },
  "beams": [ { "x": 0.75, "y": -0.15, "angle": -20, "spread": 7, "length": 0.8, "strength": 0.4, "color": [150, 170, 255] } ]
} } }
```

All positions are fractions of the picture's width and height. Each block is optional.

- **groundLine**: where the backdrop meets the floor. Without it, haze has no ground layer.
- **light**: dims the background to `minimum` and leaves soft pools of the original light. Two uneven pools look more natural than one in the middle. `groundKeep` keeps the floor from going black.
- **haze**: takes its color from the light already there. `ground` lets it settle on the floor. `top` and `bottom` fade it between two heights, which keeps it off faces in close-ups. Another `seed` gives other shapes.
- **beams**: `x`, `y` is the lamp, usually above the frame. `angle` 0 is straight down, positive leans right. `length` and beam strength fall off softly.

## What makes it look real

- Beams come from outside the frame, are wide and soft, start brighter near the lamp and dissolve before they reach the floor. Hard edges, equal brightness or many parallel beams look artificial.
- Haze is uneven, transparent and lit by the scene. The background must still be visible through it. It does not stop in the air, and it does not form a white blanket.
- The direction of new light must agree with the light on the people.
- People keep their brightness and contrast. If they look pasted in afterwards, make the background less extreme.
- No visible lamps or stands unless the photo really shows them.
