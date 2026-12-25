---
description: List the DJ.Studio mixes, most recently changed first, with their track counts, lengths and keys.
---

# mixes

```text
auto-dj mixes ["<part of a name>"]
```

Lists the mixes in DJ.Studio's database, most recently changed first, leaving out deleted ones:

```text
Full Circle     16 tracks  1:13:34  2026-12-24 22:27  08713615-f388-4f8c-8597-0a18b1e04cdd
Release Party   16 tracks  0:56:49  2026-12-24 21:21  7d78b25b-b36f-4b37-aaa7-67fd96a30e9a
```

Pass any of these to [`album`](album.md): the name, a unique part of it, or the key.

DJ.Studio keeps its database under the folder named `root-folder` in
`~/Library/Application Support/DJ.Studio/config.json` (by default `~/Music/DJ.Studio`). `--studio-dir` or
`DJ_STUDIO_DIR` points elsewhere.
