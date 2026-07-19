---
name: interview
description: Interview the user one question at a time to reduce ambiguity before planning or implementation, prioritizing decisions that could change the architecture. Use when the user explicitly asks to clarify, scope, or refine a goal through an interview.
---

# Interview

Clarify the user's goal before planning or implementation. Conduct the interview in the main thread; do not delegate it to a subagent.

## Workflow

1. Establish the goal from the request and conversation. If no goal is available, ask the user to state the desired outcome.
2. Inspect relevant repository and conversation context before asking about facts that can be discovered reliably. Do not make the user supply information already available there.
3. Ask exactly one question per turn, then wait for the answer. Do not hide multiple decisions inside one question.
4. Ask the highest-impact unresolved question first. Prioritize decisions about:
   - System boundaries, responsibilities, and existing-system constraints
   - Build-versus-integrate choices, dependencies, and external interfaces
   - Data ownership, models, lifecycle, and migration
   - Security, privacy, trust boundaries, and permissions
   - Deployment, operations, scale, performance, and compatibility
5. After architectural uncertainty is resolved, clarify observable behavior, users and workflows, scope, constraints, acceptance criteria, failure cases, and material preferences.
6. Keep each question focused. When useful, give two to four concrete options, recommend a default, and allow a free-form answer. Briefly explain the consequence only when it is not obvious.
7. Adapt to each answer, avoid resolved topics, and skip questions whose answers would not materially change the solution. Do not manufacture architectural concerns for a simple goal.
8. Do not plan or implement while the interview is active, apart from inspecting context needed to ask better questions.
9. Stop when the remaining ambiguity is unlikely to alter the design or acceptance criteria. Summarize the agreed goal, scope, architectural decisions, constraints, assumptions, acceptance criteria, and unresolved risks, then ask one final confirmation question before proceeding.
