# Questionnaire

Ask in two short rounds. Skip what is already known, and put your recommended choice first. If the user answers "you decide", use the default and say so.

## Round 1: what we work on

1. **Where are the photos?** Full folder path. After the answer, run `check-setup.ps1 -Photos <path>` and confirm the number of photos and formats.
2. **Where are the reference pictures?** A folder, one or more single pictures, or "none, I will describe it". If they are in an online folder, open or download them with the tools you have, and ask first if a download needs permission.
3. **What kind of session is it?**
   - Portraits: people are the subject
   - Landscape: nature, city or architecture without important people
   - Hybrid: people in a landscape or city
   - Mixed, decide for each photo (default)
4. **What direction do you want?** Offer: match the references closely, take only their mood (default), or natural correction. Then one open question: *What do you like most in these references, and is there anything you do not want?* Without references, ask: *Is there a photo in this folder that already looks the way you like, and one that bothers you?*

   If some photos were already edited by the user, ask which, and whether their look should stay (default: yes).

## Round 2: how we work

5. **Which photos should we start with?** One or two, or 4 to 6 for a large or mixed set. Or "you choose" (default). Show the contact sheet first if that helps.
6. **What may I change?** All on by default: color and light, skin tone, straightening, cropping. For cropping: keep the original format (default) or a fixed one, such as 4:5 or 16:9.
7. **How thorough should the review be?**
   - Balanced (default): independent review of the look, the pilot and the finished set
   - Quick: review of the pilot only. For small or simple sets
   - Thorough: also a close check of every photo. For print, clients or portfolios
8. **Where should the finished photos go?** Default: a folder `edits` inside the photos folder, with the same file names. It must not be the folder with the originals. If the user wants that folder, explain that the names would collide, and suggest a subfolder.

End with one line: *Layered PSD files, light effects, haze and Photoshop generative tools exist too, but I only use them if you ask.* Do not ask about them and do not suggest them for specific photos.

## Follow-up only if needed

- Several people with similar presence: who is the main subject, or are they equal?
- A person's skin has a strong colored light on it: keep that light (default) or neutralize it?
- The references disagree with each other: which one leads?

Ask these when you reach the photo in question, not in advance.
