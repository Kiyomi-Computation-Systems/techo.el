# Reviews

## What a review is

Sometimes Techo cannot keep both your text and the server's by itself. Then it stops and
asks you. Nothing is sent or overwritten for that note, Task or Contact until you choose.

## Seeing both sides

`M-x techo-sync-show-review` shows how your saved file and the server differ. In a Task
file, stand on the heading first.

| Key | What it does |
|---|---|
| `k` | keeps yours |
| `t` | takes the server's |
| `q` | decide later |
| `g` | looks again |

- The top of the view says what `k` and `t` do for this review.
- If either side changed since it was shown, `k` and `t` do nothing but show it as it is now.

## Getting replaced text back

When you take the server's text, Techo keeps what your file held.

| Command | What it does |
|---|---|
| `M-x techo-sync-show-replaced` | shows the kept texts, newest first; copy what you need |
| `M-x techo-sync-drop-replaced` | deletes them, after asking |

`M-x techo-sync-forget` deletes them too.

## Moving and linking

| Command | What it does |
|---|---|
| `M-x techo-move` | asks for a folder by title and changes the buffer. Save to send |
| `M-x techo-copy-link` | copies a link to the note, Task or Contact |

## What needs you

`M-x techo-status` lists all that needs you or is waiting, why, and a command to end it.
There, `x` asks which command to run, and `RET` goes to the file.

Synced buffers show it too, while you are logged in:

- in the line at the top for a note, or after the heading for a Task or Contact
- `!` means it needs you
- `C-c (` opens the review, or its line in the list

`M-x techo-tags-view` lists what is synced on this machine with a Techo tag.
