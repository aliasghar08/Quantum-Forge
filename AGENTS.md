# Quantum Forge Autonomous Deployment Rules

1. **Firebase Directory & Project**: All Firebase configuration (`firebase.json`, `.firebaserc`, `firestore.rules`, `firestore.indexes.json`) lives inside `./quantum_forge/`, not the repository root. Always `cd quantum_forge` before running any `firebase` command, and always pass `--project quantom-forge --non-interactive`.
2. **Web Hosting Build Pipeline**: Never deploy a raw `flutter build web` directory directly. Always assemble the split-hosting bundle (`hosting_dist/`) first by running `bash ./scripts/build_hosting_dist.sh` (or `bash ./build_hosting_dist.sh`) inside `quantum_forge/`, then deploy with:
   `firebase deploy --only hosting --project quantom-forge --non-interactive`
3. **Firestore Rules & Indexes**: When modifying `firestore.rules` or `firestore.indexes.json`, deploy from `quantum_forge/` with:
   `firebase deploy --only firestore --project quantom-forge --non-interactive`
4. **Authentication**: Non-interactive deployment credentials are stored in `~/.config/configstore/firebase-tools.json`. Do not set `GOOGLE_APPLICATION_CREDENTIALS` to user ADC files, and only ask the user to run `firebase login --reauth` if the CLI explicitly reports an expired token.
