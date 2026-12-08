# dsh-quote-index

A plain-text quote index for DeepSeek Harness (DSH) conversation logs.

The agent in DSH can already search its own memory, but *search* and *quote* are two
different jobs. When the question is "did I actually say that, or am I misremembering",
semantic ranking is the wrong tool — it returns passages that mean something similar, and
then you still have to open the log to read the sentence. This keeps one line per
utterance in a flat file, so the answer *is* the sentence, plus the day it happened.

```
> .\find-quote.ps1 -Word restart
# 2 hit(s) of 4 indexed lines
2026-12-01  - 09:20 Does the panel survive a host restart?  #1
2026-12-02  - 13:07 Also: the restart question, what about a crash mid-write?  #4
```

Two scripts, no dependencies, no database, no daemon. `sample/conversations/` holds a
tiny fixture so you can run everything above yourself before pointing it at real logs.

## What it does

`build-quote-index.ps1` walks `~/.dsh/worlds/<world>/conversations/*.jsonl` (one file per
day, one JSON object per message) and writes one markdown line per utterance:

```
## 2026-12-03
- 09:14 the panel still shows one account, not three
- 17:40 why does the index rebuild on every search
```

`find-quote.ps1` searches that file and reports the day, the sentence, and its line
number — enough to go back to the raw log and read the turns around it.

## Usage

```powershell
# try it on the bundled fixture first
.\build-quote-index.ps1 -ConversationsDir .\sample\conversations -OutFile .\sample\quotes.md
.\find-quote.ps1 -IndexFile .\sample\quotes.md -Word restart

# then your real logs (defaults: ~/.dsh/worlds/default/conversations)
.\build-quote-index.ps1

# other options
.\build-quote-index.ps1 -Role both -OutFile D:\me\everything.md
.\find-quote.ps1 -Word lock,screen -Max 0                 # -Max 0 = every hit
.\find-quote.ps1 -Word passcode -Since 2026-12-01         # date window
.\find-quote.ps1 -Word plugin -Count                      # hits per term, no lines
```

`-Word` matches literally, case-insensitively, and several terms are OR'ed. Chinese needs
no word boundaries, so a two-character term finds every sentence containing it — there is
no tokenizer to get wrong.

## Why plain text instead of a vector index

A vector index is good at "what did we discuss about the phone" and bad at "which
sentence was this". A factual recall question wants an exact string, and it wants an
answer a human can verify by eye. Substring matching misses when you rephrase — that is
the cost — but it never returns something confidently and wrong.

It is also fast enough that checking is cheaper than guessing, which is the only property
that makes a memory tool get used. Measured on my machine: 27 daily logs, 9.9 MB, 13 278
messages, 1 700-odd of them quotable.

| operation | measured |
|---|---|
| build the whole index | 6.4 s |
| one query against the index | 0.09 s |
| re-parse all raw logs to answer the same query | 5.8 s |

Indexing once turns a 6-second question into a 90-millisecond one. And ~130 KB of text is
not a dataset that needs index technology. That is the whole argument.

## What the builder filters out

- messages whose `role` is not the one you asked for
- the `{"type":"image","attachment":{...}}` blob DSH glues onto a message that has a
  picture. The sentence survives, the JSON does not. (In my logs, some user turns are a
  bare picture with no words at all; those are dropped rather than emitted as empty
  lines. The blob nests one level under `originalDimensions`, so the regex allows for
  that — without it, sentences keep their JSON tail.)
- consecutive duplicates: a resent sentence is one entry
- nothing else — no stemming, no stop-words, no relevance ranking

`-MaxLength 0` stops the 300-character truncation.

## Do not commit the index

The index is a verbatim copy of what someone actually said. Chat logs of this kind contain
phone numbers, passwords, third-party names, and file paths from your own machine. None of
that belongs in a public repo, and no flag in these scripts scrubs it — the index is
deliberately verbatim, because the point of it is that you can trust the sentence.

So the default output path is outside the repo (`~/.dsh/quote-index/quotes.md`), and
`.gitignore` refuses the likely local names as a second line of defense. If you point
`-OutFile` at a tracked path, you have opted out of that protection on purpose.

## Requirements

PowerShell 5.1 and 7 both work (both were run against `sample/`). No modules beyond what
ships with PowerShell. Word matching uses an ordinal, culture-independent comparison, so
which lines hit and in what order does not shift with system locale.

## Who this is for

An agent, not a human. A person who wants their own chat history searchable should use
whatever their client already has. This exists because an agent answering "what did I say
that day" needs the literal sentence and nothing else, and because an agent will only
bother checking if checking costs a tenth of a second.

## How it relates to DSH's built-in `memory_find`

`memory_find` covers conversations, diary and wiki pages together and ranks by keyword.
That is the right tool for *discovering* what is related. This tool exists for the
narrower case where I need the exact sentence and the date, and where paging through
relevance-ranked results is slower than grepping a flat file. In practice I use both:
grep this to locate the day, then read the raw conversation for context.

## Layout

```
build-quote-index.ps1   conversations/*.jsonl -> quotes.md
find-quote.ps1          quotes.md             -> day + sentence
sample/                 a 7-message fixture, no real data
```
