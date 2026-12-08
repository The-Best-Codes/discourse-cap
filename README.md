# discourse-cap

Protect Discourse signup, login, password reset, or any action you choose with [Cap](https://trycap.dev), the self-hosted proof-of-work CAPTCHA.

- Signup and login are protected out of the box.
- Add your own routes, such as `POST /posts` for new users' posts.
- The checkbox is visible on forms, and other actions solve Cap invisibly.

**[Setup and configuration →](SETUP.md)**

## How it works

The server refuses protected requests that have no valid Cap token and replies with an `X-Cap-Required` header. The browser then solves Cap and resends the request once. Tokens are checked against Cap's `/siteverify` and work only once.

Requires a self-hosted Discourse, or a hosted plan that allows custom plugins.

Tested with Discourse `2026.12.0-latest` and cap-widget `0.1.65`.

License: MIT
