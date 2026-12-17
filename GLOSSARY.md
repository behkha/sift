# Personal AI Inbox

A personal system that captures what its user shares to it, says what each one is for, and brings it back when it is useful.

## Language

**Item**:
One captured thing: a post, article, repo, **Problem** or **Idea**.
_Avoid_: Bookmark, note, card, entry

**Source**:
Where an **Item** came from: X, the web, GitHub, or the user's own ideas.
_Avoid_: Origin, channel (Telegram has its own "channel")

**Kind**:
What an **Item** is: post, article, repo, video, prompt, skill, **Problem** or **Idea**.
_Avoid_: Type, format

**Intent**:
What the user means to do with an **Item**: read, try, build, know or reference. Every **Item** has exactly one.
_Avoid_: Category, folder, status

**Done**:
The end state of an **Item**, defined per **Intent** (read: read and summarised; try: tried or installed; build: turned into a project or dropped; know: expired; reference: never done).
_Avoid_: Archived, completed

**Expiry**:
The automatic **Done** of a *know* **Item** after a set time, with no action from the user.
_Avoid_: Cleanup, decay

**Brief**:
An AI-written result made from several **Items**: one per **Recipe**, plus project briefs. The app calls both the Recipe and its result a Brief.
_Avoid_: Summary, report, synthesis

**Story**:
One news event that several *know* **Items** talk about, read as a single thing with many **Sources**.
_Avoid_: Cluster, thread, topic

**Triage**:
The short daily pass where the user confirms or changes the **Intent** and next step the AI suggested for unsure **Items**.
_Avoid_: Review, inbox zero, processing

**Problem**:
A **Kind** of **Item**: a small everyday annoyance the user noticed, captured before any solution exists.
_Avoid_: Pain point, issue, complaint

**Idea**:
A **Kind** of **Item**: a possible solution or product, often answering a **Problem**.
_Avoid_: Concept, thought

**Recipe**:
How one kind of **Brief** is made: name, what it reads from, how far back, when, and instructions. The user's to add, change, order and delete.
_Avoid_: Template (only the starting points in the New Brief sheet), brief type

**Project**:
The folder or GitHub repo an **Item** is about, set by the user. Optional.
_Avoid_: Reference (that is an **Intent**), workspace

**Scope Guard**:
The AI's note on a *build* **Item** or project brief: the smallest version worth shipping and what to cut.
_Avoid_: MVP plan, reality check
