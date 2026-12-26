# Changelog

## [0.2.0](https://github.com/bitwise-media-group/auto-dj/compare/v0.1.1...v0.2.0) (2026-12-26)


### ⚠ BREAKING CHANGES

* every Rekordbox and set command is removed (status, features, evaluate, plan, review, apply, cue-sync, usb-check, set, build-set, import-playlist, history, demo, and recording, which album replaces), along with master.db access, the cue rules, set previews and the demo set. alignment.json now names the mix (mix, mix_id, mix_version) instead of a history and date.

### Features

* **app:** add the app icon ([6d05b82](https://github.com/bitwise-media-group/auto-dj/commit/6d05b82eaa5a2b32024e46e6eb686dcd6afa3354))
* **app:** CDJ-style timelines and track tables ([e69cabb](https://github.com/bitwise-media-group/auto-dj/commit/e69cabb712e3e7ed961535236e65757444276084))
* **app:** native macOS app on AutoDJKit, built with XcodeGen ([11b6ca7](https://github.com/bitwise-media-group/auto-dj/commit/11b6ca74c04a4225a10428b24f2676d6eeadad8b))
* **app:** redesign album setup and accept cover art and recording drops ([fb7cb9c](https://github.com/bitwise-media-group/auto-dj/commit/fb7cb9cbe4dfdc8ad54920c1bf38bee51a10ee7d))
* **cues:** write the cue template on every track a write touches ([0de7dbb](https://github.com/bitwise-media-group/auto-dj/commit/0de7dbbb1eae5aef7905e302e9cbe7644c6f8cca))
* **db:** read play histories and tags, create playlists with masterPlaylists6.xml ([6ba9a2c](https://github.com/bitwise-media-group/auto-dj/commit/6ba9a2cc7fd588b1297cbdc1498fe1e5496fca92))
* **features:** stream a long recording's frame features and cache them ([5ed55e3](https://github.com/bitwise-media-group/auto-dj/commit/5ed55e3f4a5aaf874618c29f00f1da8004ed7123))
* **library:** list every track with its tags and analysis state ([79ee8a8](https://github.com/bitwise-media-group/auto-dj/commit/79ee8a88577e41d0de829248fb1b0d463bbed955))
* make albums from DJ.Studio mixes and drop the Rekordbox tool ([1580516](https://github.com/bitwise-media-group/auto-dj/commit/158051661ae716ff07b67cf3195067bc5c6b1775))
* port the engine and CLI to Swift (AutoDJKit, auto-dj) ([f479e3d](https://github.com/bitwise-media-group/auto-dj/commit/f479e3dea14adb2a2c722b577bc439ae3f78ae83))
* **preview:** 3-band waveforms and cue marks for the app's timelines ([9beeb4c](https://github.com/bitwise-media-group/auto-dj/commit/9beeb4cda117108b1abb366ca12cc34780d55261))
* **recording:** split a set recording into tagged AAC tracks by its play history ([f4942bf](https://github.com/bitwise-media-group/auto-dj/commit/f4942bfbcb20a0357ea298617f3a2785c40005db))
* **set:** build sets from intelligent playlists ([58a930c](https://github.com/bitwise-media-group/auto-dj/commit/58a930cf8a1eecfa94eb2958b6e6cd0e62ec5306))
* **sets:** build a set around picked tracks by key, tempo, vocals and energy ([5b50ad8](https://github.com/bitwise-media-group/auto-dj/commit/5b50ad8202c29d643bb139f7d130c42bfa3b5974))
* **sets:** finish transitions before the last 16 bars and avoid vocal overlaps ([13b328c](https://github.com/bitwise-media-group/auto-dj/commit/13b328c5ce6f91f90a521347ec6d156d0976efb3))
* **sets:** grade where transitions finish and let sets move any E/G ([8eb7d2c](https://github.com/bitwise-media-group/auto-dj/commit/8eb7d2cbbc07496f3bb322ad08a9a739d4978ec6))
* **sets:** import Spotify and Apple Music playlists as picks ([55c3e02](https://github.com/bitwise-media-group/auto-dj/commit/55c3e02d243ddea4470e0cf3b552f49f7839a3f2))
* **usb:** check that the cues on a USB device are still the collection's ([2395ccb](https://github.com/bitwise-media-group/auto-dj/commit/2395ccb9e2ef9346c1dfdee609a1083ecc727179))


### Bug Fixes

* **db:** keep Rekordbox's contentCue copy of the cues in step ([b8e7061](https://github.com/bitwise-media-group/auto-dj/commit/b8e70610566b1e6514dbf7699561e73bd30be659))
* **deps:** bump go to 1.27.4 ([dd4f721](https://github.com/bitwise-media-group/auto-dj/commit/dd4f721dc9092318c0d2b8ceb06fe1411a17344b))
* **deps:** update bitwise-media-group/github-workflows action to v8.1.1 ([#14](https://github.com/bitwise-media-group/auto-dj/issues/14)) ([6bac19c](https://github.com/bitwise-media-group/auto-dj/commit/6bac19ca0e12f1f58769c476a7d2c32365388551))
* **deps:** update bitwise-media-group/github-workflows action to v9 ([#62](https://github.com/bitwise-media-group/auto-dj/issues/62)) ([2187faa](https://github.com/bitwise-media-group/auto-dj/commit/2187faac3886d800aa9ed68b022f4b5eb77feb20))
* **deps:** update module modernc.org/sqlite to v1.61.0 ([#7](https://github.com/bitwise-media-group/auto-dj/issues/7)) ([fa6561d](https://github.com/bitwise-media-group/auto-dj/commit/fa6561d311a231a3c7bd5098aa1e4f1873b5ad8d))
* **deps:** update module modernc.org/sqlite to v1.61.1 ([#13](https://github.com/bitwise-media-group/auto-dj/issues/13)) ([04e213f](https://github.com/bitwise-media-group/auto-dj/commit/04e213f639498eb79a6d53af1837d615dedd16e7))
* **deps:** update module modernc.org/sqlite to v1.62.0 ([#20](https://github.com/bitwise-media-group/auto-dj/issues/20)) ([200c535](https://github.com/bitwise-media-group/auto-dj/commit/200c535174771cbba7663d00cd972e57c79576f5))
* **deps:** update module modernc.org/sqlite to v1.63.0 ([#34](https://github.com/bitwise-media-group/auto-dj/issues/34)) ([0e7c064](https://github.com/bitwise-media-group/auto-dj/commit/0e7c06485860b7528727e43974e62af298646de9))
* **deps:** update module modernc.org/sqlite to v1.64.0 ([#40](https://github.com/bitwise-media-group/auto-dj/issues/40)) ([c419fb3](https://github.com/bitwise-media-group/auto-dj/commit/c419fb33177480487028c530c7755f18e93ab217))
* **docs:** show a top-level page once in the sidebar ([a220fef](https://github.com/bitwise-media-group/auto-dj/commit/a220feffa277e79be64e1b8eeb18c9841c608733))
* **recording:** make the aligner's shared state Sendable ([d1a6125](https://github.com/bitwise-media-group/auto-dj/commit/d1a6125b37dfe61afc818fa4af65d27aa6d5ca27))
* **release:** pass mise trust through to the goreleaser sbom commands ([fbfb41f](https://github.com/bitwise-media-group/auto-dj/commit/fbfb41fcb415212e64f53a929285f84e6883ff2c))

## [0.1.1](https://github.com/bitwise-media-group/auto-dj/compare/v0.1.0...v0.1.1) (2026-10-31)


### Bug Fixes

* **deps:** update the toolchain submodule to v3.4.0 ([690585e](https://github.com/bitwise-media-group/auto-dj/commit/690585eacd4ab062be4958f3ccf1ac3ff96f3538))

## 0.1.0 (2026-10-31)


### ⚠ BREAKING CHANGES

* the binary is now auto-dj, the ADJ_* environment variables are AUTO_DJ_*, and the default work dir moved from ~/.cache/adj to ~/.cache/auto-dj (move the old cache to keep the decoded features).
* the CLI is adj instead of rekordbox-cue; ADJ_WORK, ADJ_PATH_MAP and ADJ_CLOUD_DIR replace the REKORDBOX_CUE_* variables; the work dir moves to ~/.cache/adj and the feature cache to .f32.gz files, so run adj features once. _cue_work (backups, ledger, transition cache) is unchanged.

### Features

* port rekordbox-cue to Go as adj ([a248549](https://github.com/bitwise-media-group/auto-dj/commit/a248549d3d831c2cb41c53b51a23eabc51e3da30))
* rename to auto-dj and add the generated demo set ([c1d98c6](https://github.com/bitwise-media-group/auto-dj/commit/c1d98c636bbca15268529ef69b8e84b66b2f80d6))
* **set:** play set previews at a fixed tempo, 128 BPM by default ([6205829](https://github.com/bitwise-media-group/auto-dj/commit/62058295b6557128c2e0be372b2df99131f86ae8))
