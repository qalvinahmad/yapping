# Security

Yapping handles microphone audio and API keys, so security reports are very welcome.

## Report a problem

Please do not describe the problem in a public issue. Contact the maintainer,
[@qalvinahmad](https://github.com/qalvinahmad), through the contact details on that profile.
If you cannot reach them, open an issue that only says you have a security report, without
details.

Include the app and platform, the steps to reproduce it, and what an attacker could do.
Leave out real API keys.

## Supported versions

There are no versioned releases yet. Fixes go to the `main` branch.

## Good to know

- Each app stores API keys on the device: Keychain or secure storage in the native apps,
  `localStorage` on the web. Any script running on the web app's origin can read
  `localStorage`, so treat script injection there as serious.
- Keys and audio go straight from the device to the provider you choose.
