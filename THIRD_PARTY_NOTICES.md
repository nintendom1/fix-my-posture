# Third-Party Notices

Re:Mamoritai (Fix My Posture) includes the following third-party material.

## Tabler Icons: `body-scan`

- **Used in:** the posture badge on the app icon. It is a modified version of `body-scan.svg`: scaled, drawn in white on a dark circle, with a filled head. See `Design/AppIcon/README.md`.
- **Upstream file:** [`icons/outline/body-scan.svg`](https://github.com/tabler/tabler-icons/blob/main/icons/outline/body-scan.svg)
- **Project:** Tabler Icons, https://github.com/tabler/tabler-icons
- **Copyright:** © Paweł Kuna / Tabler Icons contributors
- **License:** MIT (the full text is below and in `Design/AppIcon/TABLER-LICENSE.txt`)

```text
MIT License

Copyright (c) 2020-2026 Paweł Kuna

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The same notice is shown in the app under **Settings (gear) → Acknowledgements**.

## Chibi character sprites: dicortesia, based on Sutemo

- **Used in:** the source art for the notification character portraits. `Design/NotificationCharacter/Source/chibis_600x400.psd` is kept unmodified in this repository, and `Design/NotificationCharacter/` renders portraits from its layers. The rendered portraits (PNGs under `PostureAnalysisApp/Assets.xcassets/NotificationCharacter/`) ship in the app, and both authors are credited under **Settings → Acknowledgements → Character Artwork**.
- **Source file:** `chibis_600x400.psd` from [Female Character Chibi Sprite](https://dicortesia.itch.io/female-character-chibi) by dicortesia
- **Original characters:** [Female Character Sprite for Visual Novel](https://sutemo.itch.io/female-character) by Sutemo, which the chibi pack is based on
- **Terms:** neither author ships a license file. Their itch.io pages allow personal and commercial use and alteration, and forbid reselling the artwork on its own (the chibi pack also forbids NFT use). Credit is appreciated. The terms are quoted as read on 2026-10-22 in `Design/NotificationCharacter/Source/README.md`. No license this repository may have covers the PSD.

## Full-body story sprite: Sutemo

- **Used in:** the story character and the app icon (her smile, cropped to face and shoulders; `Design/AppIcon/README.md`). `PostureAnalysisApp/Resources/Art/Sprites/full/` holds transparent layers rendered from the silver-hair hoodie variant of the layers in `Female Sprite by Sutemo 2.psd`. Details and the exact layers are in `Design/RePhase/SOURCES.md`.
- **Source:** [Female Character Sprite for Visual Novel](https://sutemo.itch.io/female-character) by Sutemo
- **Terms:** the page says it "can be used in personal or commercial projects" but not resold on its own, and the artist's comments allow editing. It says nothing about redistributing the PSD, so **the PSD is not committed** to this public repository (owner decision, 2026-12-14). Only the rendered layers of one character ship.
- **Credit:** Settings → Acknowledgements → Character Artwork.

## Gym backdrop photograph

- **Used in:** the story and home backdrops. `PostureAnalysisApp/Resources/Art/Backdrops/` holds a cropped, resized derivative and a blurred copy of it.
- **Photographer:** Max Vakhtbovych
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/interior-of-modern-fitness-club-with-various-machines-and-equipment-7031705/)
- **Source ID:** 7031705
- **License/status:** Pexels License
- **Processing:** crop, resize and Gaussian blur only; no generative alteration. See `Design/RePhase/SOURCES.md`.
## Music: Lite Saturation, Sparkling Twilight

- **Used in:** the opening, Home and Settings music (`PostureAnalysisApp/Resources/Music/`).
- **Work:** [Sparkling Twilight (Background Piano Instrumental)](https://freemusicarchive.org/music/lite-saturation/shimmer-of-affection/sparkling-twilight-background-piano-instrumental/) by Lite Saturation, from the album *Shimmer of Affection*
- **License:** Creative Commons Attribution-NoDerivatives 4.0 International (CC BY-ND 4.0)
- **Edits:** none. The file is bundled unmodified and plays as background music. Because the repository is public and the license allows sharing only unmodified copies, no animation is synchronized to the music (owner decision, 2026-12-14).
- **Credit:** Settings → Acknowledgements → Music.

## Music: Starlight Platformer Music Pack

- **Used in:** the menu, workout and story music (`PostureAnalysisApp/Resources/Music/`), eight of the pack's tracks, unmodified.
- **Author:** juanjo_sound
- **Terms:** the pack's read-me says "You have my permission to basically do anything with this music." No license file ships with it, and the download page address is to be confirmed by the owner (see `Design/Audio/SOURCES.md`).
- **Credit:** Settings → Acknowledgements → Music.

## Exercise Photography

Each bundled exercise thumbnail is a cropped/resized derivative of the specific photograph below. Only crop and resize were used; no AI generation or generative alteration was performed. These credits and exact-source links also appear under **Settings → Acknowledgements → Exercise Photography**.

### Air Squat

- **Asset:** `ExerciseThumbnails/air_squat`
- **Photographer:** Polina Tankilevitch
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/women-working-out-in-the-room-6516212/)
- **Source ID:** 6516212
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Dumbbell Row

- **Asset:** `ExerciseThumbnails/dumbbell_row`
- **Photographer:** Airam Dato-on
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/woman-lifting-weights-in-a-gym-13106582/)
- **Source ID:** 13106582
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Hammer Curl

- **Asset:** `ExerciseThumbnails/hammer_curl`
- **Photographer:** Staff Sgt. Lucas Vega
- **Source:** DVIDS / U.S. Marine Corps; [exact original source page](https://www.dvidshub.net/image/6272440/okinawa-marine-maintains-physical-readiness-covid-19-environment)
- **Source ID:** 6272440; VIRIN 200710-M-CX982-0165
- **License/status:** U.S. government work; public domain in the United States
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Push-Up

- **Asset:** `ExerciseThumbnails/push_up`
- **Photographer:** Polina Tankilevitch
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/woman-doing-push-up-6516167/)
- **Source ID:** 6516167
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Shoulder Press

- **Asset:** `ExerciseThumbnails/shoulder_press`
- **Photographer:** Senior Airman Greydon Furstenau
- **Source:** U.S. Air Force / Wikimedia Commons; [exact original source page](https://commons.wikimedia.org/wiki/File:Discipline_in_motion,_Incirlik_Airman_inspires_others_through_fitness_(9444781).jpg)
- **Source ID:** 9444781; VIRIN 251104-F-XM554-1092
- **License/status:** U.S. government work; public domain in the United States
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Triceps Extension

- **Asset:** `ExerciseThumbnails/triceps_extension`
- **Photographer:** Miguel González
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/a-woman-lifting-a-dumbbell-14623619/)
- **Source ID:** 14623619
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Stiff-Legged Dumbbell Deadlift

- **Asset:** `ExerciseThumbnails/stiff_leg_deadlift`
- **Photographer:** marcuschanmedia (Pexels contributor)
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/female-weightlifter-performing-deadlift-in-gym-29825217/)
- **Source ID:** 29825217
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Dumbbell Rear Lunge

- **Asset:** `ExerciseThumbnails/rear_lunge`
- **Photographer:** Anna Shvets
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/senior-man-doing-sport-exercises-5067741/)
- **Source ID:** 5067741
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Lateral Raise

- **Asset:** `ExerciseThumbnails/lateral_raise`
- **Photographer:** Andrea Piacquadio
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/man-in-gray-tank-top-holding-black-dumbbells-3839506/)
- **Source ID:** 3839506
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Dumbbell Shrug

- **Asset:** `ExerciseThumbnails/dumbbell_shrug`
- **Photographer:** Tima Miroshnichenko
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/man-in-black-tank-top-holding-dumbbells-5327450/)
- **Source ID:** 5327450
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

### Glute Bridge

- **Asset:** `ExerciseThumbnails/glute_bridge`
- **Photographer:** Vlada Karpovich
- **Source:** Pexels; [exact original source page](https://www.pexels.com/photo/a-woman-doing-yoga-in-the-room-4534643/)
- **Source ID:** 4534643
- **License/status:** Pexels License
- **Processing:** cropped/resized derivative, 512 × 512 JPEG.

The Pexels photographs are used under the [Pexels License](https://www.pexels.com/license/). The two government photographs are official-duty U.S. government works identified as public domain in the United States on their source pages; see the [DVIDS use limitations](https://www.dvidshub.net/about/copyright). Their use does not imply endorsement by the photographers, depicted people, Pexels, Wikimedia, or the U.S. military.

The appearance of U.S. Department of War (DoW) visual information does not imply or constitute DoW endorsement.

See [the exercise thumbnail source manifest](PostureAnalysisApp/Assets.xcassets/ExerciseThumbnails/SOURCES.md) for exact asset mappings, retrieval details, crop coordinates, and final file checksums.
