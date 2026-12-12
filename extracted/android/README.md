# SMITH SERVER Android Control App

This directory is reserved for the Kotlin/Jetpack Compose administration app.

Planned screens:
- Owner sign-in and device enrollment
- Server dashboard and health
- AI provider policy (owner approval required)
- Memory and database status
- Task monitor and logs
- Backup status and restore controls

Security requirement: never hardcode the VPS owner API key in the APK. Production authentication must use owner login, MFA, short-lived tokens, refresh-token rotation, and Android Keystore storage.
