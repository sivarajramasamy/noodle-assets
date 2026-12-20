# noodle-assets

Public pictures used by Noodle lessons and exercises, served through jsDelivr by tag.

- `exercises/<grade>/...`: SVG pictures for Pre-K (`prek`), Kindergarten, and Grades 1–3. Content refers to them as `/assets/exercises/<grade>/...`; the app replaces the `/assets` prefix with its asset base URL.
- URL form: `https://cdn.jsdelivr.net/gh/sivarajramasamy/noodle-assets@<tag>/exercises/<grade>/<file>.svg`.
- Release: commit, then create a new tag (`v1.0.0`, `v1.1.0`, ...) and point the app's asset base at it. Never move or delete an existing tag: a tagged URL is cached permanently.
- Everything here is public. Never add learner data, secrets or third-party material without the right to publish it.
