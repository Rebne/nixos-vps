## Commit style

Use concise, plain-English, imperative commit messages.
Do not use Conventional Commits prefixes such as `feat:` or `fix:`.

### Subject

- Start with a capitalized imperative verb, such as Add, Fix, Remove,
  Extract, Use, Rename, Refactor, or Update.
- Describe the specific change: "Fix token expiry check", not
  "Fixed a bug" or "Update code".
- Aim for 50 characters or fewer; never exceed 60.
- Do not end with a period.
- Omit issue IDs unless required by project policy or explicitly requested.

### Scope

- Keep each commit focused on one logical change.
- If the subject needs "and", check whether the changes should be split.
- Separate unrelated changes, but keep related implementation and tests
  together when they form one coherent change.
- Do not split commits mechanically by file.

### Body

- Omit the body when not instructed otherwise

### Examples

- Add password reset endpoint
- Fix token expiry check
- Extract shared validation logic
- Remove unused configuration
- Test redirects after login failure
