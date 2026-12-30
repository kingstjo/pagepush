# ADR-004: Git Submodule Over Fork


## Context

The project needs to include Composer CMS as a dependency. Two integration strategies were considered: forking the Composer repository into the project org, or referencing it as a git submodule pinned to a specific commit SHA.

## Decision

Use a git submodule pinned to a specific commit SHA rather than a fork.

## Consequences

- The project repository stays small (~17KB of source, excluding the submodule).
- The Composer version is pinned by default and updated deliberately via an explicit submodule bump commit.
- No merge conflicts with upstream Composer changes.
- Consumers must use `--recurse-submodules` when cloning the repository (or run `git submodule update --init` after a plain clone).
