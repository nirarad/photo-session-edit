# Subjects and skin

## Who is the subject

Run `select-subject.ps1`, then decide with your own eyes. Photoshop finds what stands out, not what matters, and it often leaves out instruments, tools, second people and thin objects.

- **Main subject**: in focus, best lit, facing the camera, or looked at by others. Focus and gaze count more than size.
- **Joint main subjects**: people who act together with similar focus and size. Treat them equally.
- **Secondary**: visible people who support the scene.

Every visible person gets their own color and brightness decision. Keep joint subjects within about 0.10 `Light` of each other (`measure-skin.ps1`). A secondary person can be up to 0.15 darker, but stays readable. Leave silhouettes alone.

## Order of work

1. **Neutrals.** Find something that is really white or gray: a wall, a shirt, paper. Set the photo's white balance on it. If nothing is neutral, stay close to the original. Never add one fixed temperature or tint to every photo.
2. **Whites and blacks.** Keep highlights where the original has them, neither pushed up nor dulled to gray. Keep real blacks black.
3. **Overall exposure**, only if the whole photo is too dark. A dark face in front of a bright background is not a dark photo.
4. **Faces, in masks.** Lift a dark face inside a soft mask, within the limits under "Brightness without halos". If the background was already brightened for the face, take that back.
5. **Skin color, in the mask.** If correcting skin tints the walls, the correction belongs in the mask.

6. **Measure the change**, not only the result: `measure-skin.ps1 -Before` with neutral renders and edits rendered without crop and level. Different frames are refused if `render.ps1` made the edit. It shows how far light, color strength and hue moved. A big move on a face that looked fine in the original is a fault. For many faces use `find-faces.ps1` on the edits, look at its sheet for wrong or missing faces, then `measure-skin.ps1 -Faces`.

A skin measurement says where to look. It is not a target to reach.

## Skin

The goal is skin that looks naturally lit **in this scene**, in the direction of the reference. Colored light on skin is part of the photo.

1. Correct skin inside Camera Raw with small soft masks: `Temperature` up to about 60 against blue light, `Tint` within 20 either way, little or no exposure. Arms and hands need about half as much as faces, because they turn yellow first.
2. Use `Tint` to steer: negative if skin goes pink, positive if it goes yellow or green.
3. **Check both sides of every face.** With side light the shadow side often stays blue while the lit side looks right. Give it its own small mask, inside the face.
4. **Never recolor skin pixel by pixel toward a target color**, and never force a measured hue. It turns skin mustard with violet patches, flattens faces and makes clothes look wrong beside them.
5. **Clothes, hair and objects keep their real colors.** Compare with the camera picture. Navy that turns royal blue is a failed edit, even if the skin is good. A LUT often strengthens one color too much. Lower that color for the photo, for example `SaturationAdjustmentBlue` -15 to -25.
6. Keep rosy tones, the shading that gives a face depth, and smooth transitions. If one part of a face is yellow and its neighbor violet, the correction is too strong or the mask too small.
7. Never make one person's skin depth resemble another's, or a reference model's.
8. **Match a person to themselves.** For someone who looks pale or yellow in one photo, compare with their best photo in the same light and clothes, and move there gently.
9. Shiny spots on cheeks or nose: soften only the shine. A mask about a quarter of the face, `feather` 90, `lumMin` about 0.68, `Highlights2012` about -17, `Clarity2012` about -8, no exposure. Stronger values leave a dull red patch. Afterwards the photo's overall brightness and contrast must be unchanged.

`measure-skin.ps1` is for comparing. The final judge is the eye, against the camera picture and the last version the user liked.

## Brightness without halos

- Set `lumMin` so that the skin reacts and the background does not. Its scale is not what the eye sees, see "Finding lumMin" in [settings.md](settings.md). If both are equally bright, only the shape of the mask can separate them.
- One mask over a whole person is safe only against a black background. Otherwise use several small ellipses that end just inside the head, chest and arms.
- Beside a bright wall, lift with a mask by at most +0.3 stops. Get the rest from the photo's own exposure, as long as `check-photos.ps1` shows that the whites and the background hold.
- If a person is too bright, first lower the photo's `Highlights2012` and `Exposure2012`. Darkening with a mask leaves a dark patch around the person.
- **Check every masked photo**: render the same settings again with `-NoMasks`, then `halo-map.ps1`. Only the person may light up on the map.

## Final look at people

Zoom to 100% on each face (`zoom.ps1 -Actual`), then ask: no patches, no violet edge, no dark patch on nose, mouth or chin, teeth and the white of the eyes free of a color cast, eyes alive but not glowing, the same person looks the same across the set.

Teeth and eyes go wrong in two ways. **The cast was already there:** correcting only the skin leaves it in teeth and eyes, so they look dirty beside good skin. Correct the white balance of the whole photo first, and include them in the mask's color correction if that is not enough. Natural teeth are slightly warm, never pure white. **The mask added it:** a warm skin mask covers teeth and eyes too. If they turned yellow, measure them with `measure-skin.ps1 -Before` and a small box. If `ChromaChange` is clearly above zero, lower the mask's `amount`, or end the ellipse above the mouth or below the eyes.
