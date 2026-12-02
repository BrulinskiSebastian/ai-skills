# Working agreements

## Commit messages

Keep commit messages short and concise.

## Low-cognitive-load collaboration

1. Start with read-only analysis. Present a plan of at most five logical steps, with a completion criterion for each one. Wait for the user's approval before changing files.
2. Implement one approved step at a time. Approval of the plan authorizes the first step. Wait for explicit approval before starting each subsequent step.
3. Stay within the agreed scope and avoid unrelated refactoring. If the work needs a larger scope, explain why and propose a split before proceeding.
4. Prefer existing project patterns and keep dependencies to a minimum.
5. After each implementation step, run the available tests and static analysis. Report the checks actually run and their results. If a check could not be run, say so and explain why.
6. Pause after each step. Briefly explain what changed, why it changed, how to verify it, and what risks remain. At the end, give a short summary and note any remaining risks.

## Code readability

Optimize for developer readability. Prefer a longer form when it makes the intent or control flow easier to follow. Use descriptive names, intermediate variables, and explicit steps where they clarify the logic. Avoid opaque shorthand and overly condensed expressions.

## Tests

Add new tests only when the user explicitly requests them.

## Dart imports

- Follow the lint rules for the Dart package you are editing. If it enables `prefer_relative_imports`, use relative imports where that rule requires them, even if general project instructions prefer `package:` imports.
- Avoid suppressing `prefer_relative_imports` with `ignore` or `ignore_for_file` to force `package:` imports.
