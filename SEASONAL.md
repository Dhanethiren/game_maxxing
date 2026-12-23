# Block Cubs (kept for a seasonal update)

This branch is the complete bear-cub version of the game as released in
2.0.0 (December 2026): cub faces and ears, icon, logo, store pictures, wheel
hub, Journey guide. It is parked here; the live game is on `main`.

To bring the cubs back as a seasonal look, take these files from this branch
and adapt them to `main`:

- `lib/ui/cub_art.dart` - the cub drawing (ears, muzzle, moods)
- `tool/icon/cub.js` and `tool/generate_icons.js` - icon and banner
- `store/` - icon, banner and screenshots

Publish it as an update of the same app: keep the application ID used on
`main`, not the one on this branch.
