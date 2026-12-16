---
name: plan-checkpoint-implementation
description: >-
  Implement an agreed plan (a progress file or a plan made in the session) step by step, asking the user as soon as any ambiguity arises instead of deciding and reporting at the end. Use only when the user asks to be consulted along the way while implementing a plan (e.g. "check with me whenever something is ambiguous"); a plan and a go-ahead alone are not enough.
---

- Start from the plan: re-read its steps, scope ("Work goes in") and the guide or inputs it
  names. Keep it in a progress file (copy the layout of an earlier one if there is one):
  step table with status, Based on: <branch> at <sha>, one section per step, open questions.
- Work one step at a time; write each step's result and the reasons for its choices into the
  progress file before starting the next.
- Ambiguity = any choice the plan and its inputs do not settle and that changes the result
  (scope, naming, numbering, modelling choices, where a fix goes, which branch or commit).
  Ask at once with AskUserQuestion: self-contained questions, 2-4 options, recommended one
  first; batch the independent questions of one step. Do not build on an unanswered choice.
- An inconsistency in the inputs (earlier steps, other branches): give your assessment and a
  recommendation, then ask whether and where to fix it (new commit here, fold into the
  originating commit, other branch). Propose the exact wording or table before writing it.
- If the user's answer is itself a question or a correction, answer it and confirm the plan
  before going on.
- Commits follow the plan's pattern; validate or test each one. Record unresolved points under
  open questions, not as silent choices.
- At the end: the commits, the decisions taken, the open questions.
