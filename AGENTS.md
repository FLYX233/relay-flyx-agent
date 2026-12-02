# Repository instructions

## Git commit identity

When committing on behalf of the repository maintainer, use `FLYX233` as both the Git author and committer name and `232635764+FLYX233@users.noreply.github.com` as the email address.

Set the identity in the current repository:

```sh
git config --local user.name FLYX233
git config --local user.email 232635764+FLYX233@users.noreply.github.com
git var GIT_AUTHOR_IDENT
git var GIT_COMMITTER_IDENT
```

Verify both identities before committing. If an environment variable overrides the local settings, correct it for the commit command. Preserve existing author and committer metadata when importing other people's commits.
