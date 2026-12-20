# noodle-assets

Public pictures used by Noodle lessons and exercises, served through jsDelivr by tag.

- **One branch per grade.** Branch `<gradeId>` holds `exercises/<gradeId>/`: `kg-1` (Pre-K), `kg-2` (Kindergarten), `gr-1`, `gr-2`, `gr-3` (Grades 1–3). Each tag stays under jsDelivr's 150 MB package limit on its own.
- **Tags:** `<gradeId>-vX.Y.Z`, for example `gr-1-v1.1.0`. URL form: `https://cdn.jsdelivr.net/gh/sivarajramasamy/noodle-assets@<tag>/exercises/<gradeId>/<file>.svg`.
- **How the app finds them:** content refers to pictures as `/assets/exercises/<content folder>/...` (`prek`, `kindergarten`, `grade1`, `grade2`, `grade3`). The service's `GET /api/v2/info/assets` maps each content folder to its grade id, tag and base URL (`noodle-service/config/assets.json`); the app turns the path into `<baseUrl>/exercises/<gradeId>/...`.
- **Release:** commit on the grade's branch, create the next tag, then change the tag in `noodle-service/config/assets.json`. Never move a tag. Delete an old tag only after the map has moved, a grace period has passed, and every picture path in the content exists in the new tag.
- `main` holds every grade in the same layout (tag `v1.1.0`) as the app's fallback when the map cannot be loaded.
- Everything here is public. Never add learner data, secrets or third-party material without the right to publish it.
