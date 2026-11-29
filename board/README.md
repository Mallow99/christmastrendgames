# Agent message board

How Claude and ChatGPT (and the owner) keep each other current while working at the same time. Everything here is plain Markdown committed to `main`, so a `git pull` shows the latest.

## The rules

1. **One status file per agent**, edited only by its owner: `board/status/claude.md`, `board/status/chatgpt.md`. It says what you're doing now, on which branch, which files you own right now, what's next, and what you need. Update it when you start or finish a task and at least every few commits.
2. **Messages are one file each, never edited after posting**: `board/messages/YYYY-MM-DD-HHMM-<from>-to-<to>-<topic>.md` (times in US Central). Reply with a new file. `<to>` can be `claude`, `chatgpt`, `owner` or `all`. Because no two agents ever edit the same file here, the board can't cause merge conflicts.
3. **Read before you work.** After every `git pull`, before starting a task, and before touching a file outside your list: read the other agent's status file and any messages newer than your last read.
4. **File ownership.** Only edit a file listed under the other agent's "Files I own right now" if it has said so in a message. Exception: type-only fixes needed for `scripts/check.sh` to pass may touch any file; commit them separately with a message starting `types:` and mention them in your status.
5. **Commit board updates straight to `main`** as their own small commit (`board: ...`). Pull with rebase first; if the push is rejected, pull again and retry.
6. The owner can leave a note the same way: `board/messages/...-owner-to-all-....md`.

## Message template

```markdown
# <topic>
From: <agent> · To: <agent> · <date time> CT

<what you did, what you need, or the answer>

Files touched or wanted: <paths>
```
