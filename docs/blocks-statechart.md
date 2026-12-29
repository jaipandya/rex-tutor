# The blocks chapter, state by state

Beyond the terminal (`chapters/13-blocks.lua`) meets things other chapters don't. Rex may not have
these blocks yet. Rex may be updated or downgraded between two starts. Rex runs the practice block, a
card called Today, only while the chapter is open. And the learner can close the card at any moment.

`tests/test_blocks_statechart.lua` walks the real driver through every state these can lead to. It
fails if a rule below breaks, or if the moves it sees differ from the table here. To print the moves
after a change, run `STATECHART=1 rex do tests/run.lua only=blocks_statechart`.

## Rules

- The card is declared to Rex only while the chapter is open and this Rex can show it.
- The tutor closes every open card before it takes the declaration away. This includes the first start after a crash.
- What Rex offers decides whether the chapter opens. The version and channel never do.
- Being turned away never marks the chapter done. The tutor offers it once when Rex can show it.
- Leaving never loses the learner's place.
- With the card closed, the step says how to open it again.
- Every place has a way out, and every screen fits 48 columns.

## The main path

```mermaid
stateDiagram-v2
    Before --> Intro: enter
    Before --> Gate: enter
    Gate --> After: enter
    Closed --> Offer: start
    Offer --> Intro: open the offer
    Intro --> Steps: enter
    Steps --> WithCard: do step
    WithCard --> NoCard: close card
    NoCard --> WithCard: open card
    WithCard --> Steps: do step
    Steps --> Questions: enter
    Questions --> After: enter
    After --> Closed: quit
    After --> Finale: enter
    WithCard --> Crashed: crash
    Crashed --> WithCard: start
```

## Places

| Place | What it is |
| --- | --- |
| Before | In a chapter before this one |
| Gate | The course reached the chapter, and this Rex can't show it |
| GateVisit | The learner asked for the chapter from somewhere else, and this Rex can't show it |
| Intro | The chapter's first screen |
| Steps | A step that doesn't need the card |
| WithCard | Changing the card, or adding to it, with the card open |
| NoCard | The same steps with the card closed: the tutor says how to open it again |
| Questions | The end of the chapter and its questions |
| After | In a chapter after this one |
| Finale | The course is finished |
| Offer | Rex can show the chapter now, so the tutor offers it once |
| Menu | The menu |
| Closed | The tutor was closed |
| Crashed | The tutor stopped without cleaning up |

## Every move

| From | To | When |
| --- | --- | --- |
| Before | Gate | enter |
| Before | GateVisit | go to blocks |
| Before | Intro | enter, go to blocks |
| Before | After | go to another |
| Before | Menu | menu |
| Before | Closed | quit |
| Before | Crashed | crash |
| Gate | Intro | go to blocks |
| Gate | After | enter, go to another |
| Gate | Finale | enter |
| Gate | Menu | menu |
| Gate | Closed | quit |
| Gate | Crashed | crash |
| GateVisit | Before | enter |
| GateVisit | Intro | enter, go to blocks |
| GateVisit | Steps | enter |
| GateVisit | WithCard | enter |
| GateVisit | NoCard | enter |
| GateVisit | Questions | enter |
| GateVisit | After | enter, go to another |
| GateVisit | Finale | enter |
| GateVisit | Menu | menu |
| GateVisit | Closed | quit |
| GateVisit | Crashed | crash |
| Intro | GateVisit | go to blocks |
| Intro | Steps | enter |
| Intro | After | go to another |
| Intro | Closed | quit |
| Intro | Crashed | crash |
| Steps | GateVisit | go to blocks |
| Steps | Intro | go to blocks |
| Steps | WithCard | do step, skip |
| Steps | NoCard | skip |
| Steps | Questions | enter, skip |
| Steps | After | go to another |
| Steps | Closed | quit |
| Steps | Crashed | crash |
| WithCard | GateVisit | go to blocks |
| WithCard | Intro | go to blocks |
| WithCard | Steps | do step, skip |
| WithCard | NoCard | close card |
| WithCard | After | go to another |
| WithCard | Menu | menu |
| WithCard | Closed | quit |
| WithCard | Crashed | crash |
| NoCard | GateVisit | go to blocks |
| NoCard | Intro | go to blocks |
| NoCard | Steps | skip |
| NoCard | WithCard | open card |
| NoCard | After | go to another |
| NoCard | Menu | menu |
| NoCard | Closed | quit |
| NoCard | Crashed | crash |
| Questions | GateVisit | go to blocks |
| Questions | Intro | go to blocks |
| Questions | After | answer, enter, go to another |
| Questions | Finale | answer, enter |
| Questions | Closed | quit |
| Questions | Crashed | crash |
| After | GateVisit | go to blocks |
| After | Intro | go to blocks |
| After | Finale | enter |
| After | Closed | quit |
| After | Crashed | crash |
| Finale | GateVisit | go to blocks |
| Finale | Intro | go to blocks |
| Finale | After | go to another |
| Finale | Closed | quit |
| Finale | Crashed | crash |
| Offer | Intro | go to blocks, open the offer |
| Offer | After | enter, go to another |
| Offer | Finale | enter |
| Offer | Closed | quit |
| Offer | Crashed | crash |
| Menu | Before | enter |
| Menu | Gate | enter, go to blocks |
| Menu | GateVisit | enter, go to blocks |
| Menu | Intro | go to blocks |
| Menu | Steps | enter |
| Menu | WithCard | enter |
| Menu | NoCard | enter |
| Menu | Questions | enter |
| Menu | After | go to another |
| Menu | Closed | quit |
| Menu | Crashed | crash |
| Closed | Before | start |
| Closed | Gate | start, start at blocks |
| Closed | GateVisit | start at blocks |
| Closed | Intro | start, start at blocks |
| Closed | Steps | start |
| Closed | NoCard | start |
| Closed | Questions | start |
| Closed | After | start |
| Closed | Finale | start |
| Closed | Offer | start |
| Crashed | Before | start |
| Crashed | Gate | start, start at blocks |
| Crashed | GateVisit | start at blocks |
| Crashed | Intro | start, start at blocks |
| Crashed | Steps | start |
| Crashed | WithCard | start |
| Crashed | NoCard | start |
| Crashed | Questions | start |
| Crashed | After | start |
| Crashed | Finale | start |
| Crashed | Offer | start |
