# Commands

```text
auto-dj [album] "<mix>" <recording> --art COVER [flags]
auto-dj mixes ["<part of a name>"]
```

| Command             | What it does                                             |
| ------------------- | -------------------------------------------------------- |
| [`album`](album.md) | Split a recording of a DJ.Studio mix into a tagged album |
| [`mixes`](mixes.md) | List the DJ.Studio mixes                                 |

Both read DJ.Studio's database and never write to it. Every command also takes:

| Flag           | Default                                   | What                                       |
| -------------- | ----------------------------------------- | ------------------------------------------ |
| `--studio-dir` | DJ.Studio's root folder (`DJ_STUDIO_DIR`) | The folder holding DJ.Studio's `Database/` |
| `--work-dir`   | `~/.cache/auto-dj` (`AUTO_DJ_WORK`)       | The feature cache and the albums           |

Each is also a mise task that builds this checkout and runs it: `mise run album "Full Circle" mix.wav --art cover.jpg`.
