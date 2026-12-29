# Level and crop

## Level

1. Run `measure-level.ps1` on the neutral, uncropped renders. Confidence below about 3 is weak. High confidence only means many parallel lines, not that they should be vertical.
2. Look for true lines: walls, door frames, the sea horizon, building edges, stage or table edges. Ignore curtains, clothes, stands, folding legs, trees, slopes and anything built at an angle.
3. Tilt or perspective? If left and right verticals lean opposite ways, the camera pointed up or down. Only the lean near the center is tilt. If all lean the same way, it is tilt.
4. Set `level` to the measured tilt. Leave it out below about 0.5 degrees, when the evidence disagrees, or when the tilt is clearly intended. A sea horizon is worth correcting from 0.3 degrees.
5. Always add `keep` boxes with `level`, because turning needs a tighter frame.

## Crop

Safety first:

1. Never cut fingers, hands, heads, hair, feet, instruments, tools, tower tops or reflections that are whole in the original. List them in `keep`. If something is already cut by the frame, do not cut it further.
2. Leave visible space around hands and tips. Do not cut people at wrists, elbows, knees or ankles.

Then composition:

3. Remove distractions at the edges: stray gear, bright spots, half objects. Cut empty foreground that adds nothing.
4. Eyes or main subject near a third line. Keep a centered frame when symmetry is the point. Horizon on a third, not in the middle, unless there is a reflection.
5. More space on the side the subject looks, moves or plays toward, and modest headroom. For two people keep both and the space between them.
6. One aspect ratio across the set, normally the original. Equal width and height fractions keep it. Change it when keeping it would leave dead space or cut something important.
7. Crop lightly. No crop is a valid choice.

If the wanted frame does not exist because something was cut in the camera, say so. Extending the picture is generative work, on request only.
