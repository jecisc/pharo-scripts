---
name: work-with-agents
description: Decide whether to use agents, then choose their number, model, effort and brief. Use before launching any agent or workflow, before sending an agent back to work, and when the user asks for prototypes, reviews or work in parallel.
---

# Work with several agents

The context is most of the cost: each request reads the whole conversation again. An agent with a short brief and a short life costs about 2 % of a 5-hour window, and one that is sent back to work for hours up to 12 %.

## 1. Is an agent needed?

Launch one for:
- a piece of work that is independent of the others and would take you more than 15 minutes;
- a prototype;
- a review by somebody who did not write the code.

Do the rest yourself. A script answers a question about numbers for less than an agent.

## 2. The mode

The user chooses. The mode is **speed** until they say otherwise.

| | Speed | Economy |
|---|---|---|
| Agents at a time | 5 at most | none, or 1 if the user agrees |
| Pieces | in parallel | one after the other, by yourself |

Ask before going over these numbers. In both modes, look at the usage of the plan before launching several agents, and keep enough for the merge, the tests and the report.

## 3. The model and the effort

Set both each time you launch an agent: without them, it takes the model and the effort of the session.

| Role | Model | Effort |
|---|---|---|
| Search, collect, prototype "does it work at all?" | haiku | medium |
| Measure, prototype "is it the right design?" | sonnet | medium |
| Build, correct, review, find a hard bug | opus | high |

- Use `max` only when the user asks for it.
- Haiku costs five times more once its context is over 100,000 tokens, and an agent starts with about 47,000. Give it one question and few files to read.

## 4. A prototype is an answer

It answers one question, written in its brief. Its code is thrown away.

- **10 minutes and about 30 requests at most.** When the time is over, it reports what it knows and what blocks it. An unfinished answer is an answer.
- It stops as soon as the question is answered: no tests, no clean code, no documentation, no second idea.
- Several ideas are several prototypes, launched together.

It ends with a report of one page at most, which must save the search to the one who builds:
1. **Answer:** yes, no or not known, in one sentence.
2. **Proof:** what was run, and what it gave.
3. **What works:** the smallest code that ran, with the exact classes, selectors and options.
4. **Where:** the classes and files to change in the project.
5. **Traps:** what failed and why, so that nobody tries it again.
6. **Not checked.**

Copy the points 3 to 5 in the brief of the agent that builds. A "no" from Haiku is checked once by a stronger model before the idea is dropped, because the prototype may be what failed.

## 5. The brief

One page at most. The agent knows nothing else, so give:
- the goal, and what the user will see;
- the files and classes to start from, and what is already known or ruled out;
- the decisions already taken;
- what it must not touch, and what the other agents do at the same time;
- when it is done, how to check it, and a time limit (30 minutes for building, 15 for a review);
- the report: 200 words at most, with what is not done or not checked.

Ask for a commit after each finished part, so that a stopped agent loses nothing.

## 6. One life for each agent

A new piece of work gets a new agent with a new brief. Send a message to an existing one only for a question about its report, or a correction that takes it a few minutes.

## 7. In Pharo

- Tell the agent in its brief to load the `pharo-recipes` skill: it has the scripts for the points below.
- Each agent has its own image and its own clone. Two agents never write in the same one, nor in those of the user.
- An image made from another one keeps repositories that point to the clone of the user: the agent forgets them first, then registers its own clone.
- When a class moves to another package, load the code twice and check that the class is there.
- Delete the images of the agents once their work is merged.

## 8. The end

1. Merge the parts yourself, and check the diff: a report is not a proof.
2. Run all the tests once.
3. For a big change, launch one last agent that built nothing. It uses the result as the user will. This found a page that came back empty although all the tests passed.
4. Tell the user what each agent brought, and what was not checked.
