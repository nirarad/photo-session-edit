# Generative fill, only on request

Use it only when the user asked for invented content in a specific photo, for example "extend the background to the right" or "remove the sign". Permission for one photo is not permission for the set. Do not suggest it as a fix for a color, light or crop problem.

## Before

Tell the user once, in one or two sentences: the photo is sent to Adobe's servers, it uses their generative credits, and parts of the result are invented. Continue if they agree. If their request already shows that they know this, go on.

## Do it

```powershell
# Extend the canvas by 20% on the right
& <skill>\scripts\generative-fill.ps1 -Image <edit.jpg> -Out <new.jpg> -Extend '0,0,0.2,0' -UserAskedForThis
# Fill an area (points as fractions of the photo)
& <skill>\scripts\generative-fill.ps1 -Image <edit.jpg> -Out <new.jpg> -Area '0.8,0.6 0.95,0.6 0.95,0.9 0.8,0.9' -Prompt 'plain dark wall' -UserAskedForThis
```

- An empty prompt continues the surroundings, and is usually best for extending.
- A layered `.psd` is saved beside the JPEG, so the user can choose other variations in Photoshop.
- Save as a new file (`<name>_extended.jpg`), beside the real edit. Never replace it.

## Limits

- Never over or touching a person's face, body or hands, and never to change a person's looks, age, clothes or expression.
- Not for documentary or news photos, evidence, or anything presented as an unchanged record. Say so if it seems to be one.
- If another photo of the session shows the real object in similar light, copy the real object instead.

## After

1. Zoom on the seam and on **every** invented object. Legs, stands, feet, hands, text and repeating patterns are often wrong.
2. Confirm that the real area is unchanged: `check-untouched.ps1` after an `-Area` fill, with a mask of the filled area and `-OutsideMask`.
3. Tell the user which parts are invented.
4. If two tries fail, stop and say so.
