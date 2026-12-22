# Personal AI Inbox

A personal system that captures what its user shares to it, says what each one is for, and brings it back when it is useful.

## Language

**Item**:
One captured thing: a post, article, repo, **Problem**, **Idea**, or something from life the user ruled out.
_Avoid_: Bookmark, note, card, entry

**Source**:
Where an **Item** came from: X, the web, GitHub, or the user's own ideas.
_Avoid_: Origin, channel (Telegram has its own "channel")

**Kind**:
What an **Item** is: post, article, repo, video, prompt, skill, docs, link, **Problem**, **Idea**, or thing (something from life, written down as a **No**).
_Avoid_: Type, format

**Intent**:
What the user means to do with an **Untried** **Item**. The user's to add, change, order and delete; Read, Try, Build, Ideas, Problems, Know and Reference are the starters. Every **Item** has exactly one, except a thing from life.
_Avoid_: Category, folder, list, status

**Start**:
Beginning an **Item** with Claude's help, the way its **Intent** says. An **Intent** without Start instructions holds things you keep, not things you do.
_Avoid_: Open (that is the source), run, launch

**Untried**:
An **Item** that has no **Verdict** yet.
_Avoid_: Open, backlog, to-do

**Try**:
One dated attempt at an **Item**, with what happened.
_Avoid_: Attempt, session, run

**Verdict**:
How a **Try** ends: Works, No or Never. Recorded in one action.
_Avoid_: Done, result, rating

**Works**:
The state of an **Item** that was worth it. It is not checked again.
_Avoid_: Done, completed, archived

**No**:
Something the user ruled out, in Sift or in life: an **Item** in the state Ruled out, with its **Tries**, reason and age. Dropping an **Item** is a No with zero tries.
_Avoid_: Dropped, rejected, failure, archive

**Never**:
A **No** with a serious downside. It is not offered again.
_Avoid_: Blocked, banned

**Ready**:
A **No** that may come back: its wait is over, or something **Changed** it.
_Avoid_: Due, overdue, stale

**Changed**:
Said of a **No** when something the user saved, or the web, answers its reason. The evidence is one sentence, Now.
_Avoid_: Update, match

**Retest**:
A **Try** of a **No**. Sift offers one a month.
_Avoid_: Review, reminder, second chance

**Outcome**:
One line on what came of the latest **Try**, in the user's words or Claude's. For a **No** it is the reason, shown as Then.
_Avoid_: Result, note, takeaway

**First try**:
One of at most three **Untried** **Items** This month offers for the day.
_Avoid_: Pick, suggestion, task, to-do

**Expiry**:
News leaving by itself after the time its **Intent** sets (Know: 30 days). It is no **Verdict** and is in no list.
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
A **Kind** of **Item**: a small everyday annoyance the user noticed, captured before any solution exists. It starts in the Problems **Intent**.
_Avoid_: Pain point, issue, complaint

**Idea**:
A **Kind** of **Item**: a possible solution or product, often answering a **Problem**. It starts in the Ideas **Intent**.
_Avoid_: Concept, thought

**Recipe**:
How one kind of **Brief** is made: name, what it reads from, how far back, when, and instructions. The user's to add, change, order and delete.
_Avoid_: Template (only the starting points in the New Brief sheet), brief type

**Project**:
The folder or GitHub repo an **Item** is about, set by the user. Optional.
_Avoid_: Reference (that is an **Intent**), workspace

**Scope Guard**:
The AI's note on an **Item** worth building, or a project brief: the smallest version worth shipping and what to cut.
_Avoid_: MVP plan, reality check
