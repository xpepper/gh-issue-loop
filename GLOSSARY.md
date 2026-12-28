# Issue Loop

A tool that takes one GitHub issue at a time from a repository, has a coding agent plan it, waits for a person to approve the plan, and has the agent implement it as a draft pull request.

## Language

**Target Repository**:
The repository whose issues the tool works on, as opposed to the repository that holds the tool.
_Avoid_: Project, host repo

**Harness**:
The coding agent CLI that writes a **Plan** and carries it out.
_Avoid_: Agent, model, backend, provider

**Readiness Label**:
The issue label by which a maintainer says that an issue may be worked on.
_Avoid_: Trigger label, queue label

**Eligible Issue**:
An open issue that carries the **Readiness Label**, is not in progress or blocked, and has no pull request that would close it.
_Avoid_: Viable issue, candidate, next issue

**Plan**:
The **Harness**'s written proposal for resolving one **Eligible Issue**, produced without changing any file in the **Target Repository**.
_Avoid_: Spec, design, brief

**Approval Gate**:
The point at which a person decides what happens to a **Plan**. Nothing is implemented before it.
_Avoid_: Review, confirmation, checkpoint

**Issue Worktree**:
The separate checkout in which one issue is planned and implemented.
_Avoid_: Sandbox, workspace

**Issue Lock**:
The mark by which one running loop holds an issue, so that other loops in the same clone pass over it.
_Avoid_: Claim, reservation, lock file

**Review**:
The examination of a finished change by a **Harness** session that did not write it, which also fixes what it finds.
_Avoid_: Check, verification, approval

**Outcome**:
The **Harness**'s own statement, after carrying out a **Plan** or after a **Review**, that the work is ready for the next step or that it is not.
_Avoid_: Result, status, verdict
