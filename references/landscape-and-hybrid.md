# Landscape, city and hybrid

Status: the tools were tested on painted landscapes and on people in low light, not yet on a real landscape session. Be extra careful on the pilot, and tell the user if something behaves oddly.

## Find the subject first

A landscape has a subject too: a peak, a tree, a building, a lit window, a line leading somewhere. Name it before you edit. `select-subject.ps1` helps when one thing stands out. When its answer is random, choose it yourself: the place of strongest contrast, light or converging lines. The edit should lead the eye there.

## Landscape

1. **Tone first.** Protect the sky (`Highlights2012` down), open the ground a little (`Shadows2012` up, rarely over 40), and keep a real black.
2. **Sky and ground separately.** Use a `linear` mask from the top to just below the horizon, with `lumMin` so trees and roofs stay out. `select-subject.ps1 -What Sky` gives the horizon position and shows what sticks into the sky.
3. **No glow line.** A bright band along the horizon, roofs or branches means the sky mask is too strong or ends too sharply. This is the most common fault. Check it with `halo-map.ps1` and at 100%.
4. **Colors of nature.** Greens drift to neon and blues to cyan quickly. Prefer `Vibrance` to `Saturation`, and adjust `SaturationAdjustmentGreen` or `HueAdjustmentGreen` slightly down rather than everything up. Snow, clouds and fog stay near neutral, with the color of the light.
5. **Depth.** Distance is naturally paler and bluer. `Dehaze` over about 15 on the whole photo removes it. Use it locally and lightly.
6. **Keep the time of day.** Blue hour stays blue. A reference shot at sunset does not turn noon into sunset.
7. `Clarity2012` and `Texture` for rock, bark and buildings, not for sky or water.

## City and architecture

- Verticals matter more than the horizon. If they lean opposite ways, that is perspective: say so, and correct it only if the user wants (`PerspectiveUpright`: 1 auto, 3 level, 4 vertical, in the photo's settings. It moves the frame, so check crops again).
- Mixed lamps: keep the warm windows and the cool street unless they hurt the subject.
- Do not remove signs, wires or people. That is generative work, on request only.

## Hybrid: people in a place

1. Decide who leads. **Person leads**: large, in focus, looking at us. Edit the skin first, then fit the place around it. **Place leads**: small person who gives scale. Keep the person readable, do not lift them out of the light.
2. One light for both. A person brighter or warmer than the sun allows looks pasted in. Balance with the overall exposure first, and with masks up to about +0.3 stops.
3. Make the look for the place, then protect skin: check faces after the LUT, and correct them with small masks. Green grass and blue sky throw color on skin. Reduce it, do not remove it.
4. Sky masks run through heads. Use `lumMin`, or end the gradient above the head.
5. Crop for both: space in the direction the person looks or walks, no horizon through the neck or eyes if the crop can avoid it, and nothing growing out of the head.
