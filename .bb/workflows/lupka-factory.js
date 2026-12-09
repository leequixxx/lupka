export const meta = {
  name: "lupka-factory",
  description: "Take one Lupka issue through planning, implementation, review and a draft PR.",
  phases: [
    { title: "Plan" },
    { title: "Implement" },
    { title: "Review" },
    { title: "Draft PR" },
  ],
  inputSchema: {
    type: "object",
    required: ["issue"],
    properties: { issue: { type: "integer", minimum: 1 } },
    additionalProperties: false,
  },
};

const issue = args.issue;
const context = `Work on leequixxx/lupka issue #${issue}. Follow AGENTS.md and CONTRIBUTING.md.
Work only in the dedicated issue worktree supplied by the origin thread.
Record actual evidence and report any blocker, including unavailable checks.
Only the Draft PR stage may push the issue branch and publish a draft PR. Leave merging to the maintainer.`;

const project = `Use GitHub user project leequixxx/3 (Lupka). Board and Roadmap are views of
the same item. Identify the item by the leequixxx/lupka ISSUE node, even when a PR is linked.
Read current GitHub state before a write, reuse the existing item, verify the result by reading
it back, and report access failures. Change only the selected issue's Status. Preserve roadmap
dates, parent and sibling items; a planned date is not a deadline or an actual date to infer.`;

const report = { type: "string", minLength: 1 };
function worker(stage, task, properties) {
  const prompt = context + "\n" + task;
  const schema = {
    type: "object",
    properties,
    required: Object.keys(properties),
    additionalProperties: false,
  };
  switch (stage) {
    case "Plan":
      return agent(prompt, { phase: stage, provider: "codex", model: "gpt-6.2-sol", reasoningLevel: "medium", schema });
    case "Implement":
      return agent(prompt, { phase: stage, provider: "codex", model: "gpt-6.2-sol", reasoningLevel: "high", schema });
    case "Review":
      return agent(prompt, { phase: stage, provider: "codex", model: "gpt-6.2-astra", reasoningLevel: "high", schema });
    case "Draft PR":
      return agent(prompt, { phase: stage, provider: "codex", model: "gpt-6-luna", reasoningLevel: "medium", schema });
    default:
      throw new Error("Unknown workflow stage: " + stage);
  }
}

const plan = await worker("Plan", `Read the open issue and the relevant ADRs. Inspect the worktree,
current branch, origin and current upstream main. Check for an existing PR or work already underway.
${project}
Read Status, Start date, Target date, parent issue, and relevant blocking dependencies.
Record missing membership or empty fields explicitly. Include scheduling conflicts in the plan.
A missing date alone is not a blocker. Respect work owned by another contributor. Check the
repository's readiness criteria, including for a Backlog issue explicitly selected by the user.
If the issue is an epic, identify its independently reviewable sub-issues and stop for selection.
Report blocked if this is the primary checkout, belongs to another task, or contains unrelated changes.
An existing linked PR is a reason to return its URL and stop. If a previous run already opened
the matching draft but stopped before updating the board, return its URL in existingDraftUrl
only after checking its repository, issue link, issue branch and open draft state.
Otherwise return an empty string. Map each acceptance criterion to
an implementation step and an observable check. Include the absolute worktree path and proposed
issue-prefixed branch in detail. Raise unresolved product decisions. This stage is read-only.`,
  { ready: { type: "boolean" }, detail: report, existingDraftUrl: { type: "string" } });

async function syncDraft(url) {
  const board = await worker("Draft PR", `${project}
Verify that ${url} is an open draft PR in leequixxx/lupka, targets main, uses this issue's
branch and explicitly links the issue. If any check fails, report blocked. Ensure the issue
item exists (add the issue once if missing). Set Status to In Review if it is In Progress,
newly added or unset. If already In Review, verify it. Report any other status for human
reconciliation. Read back the issue item, its URL, status and both roadmap dates.
Return synced only after confirming In Review. Include the issue and PR URLs in detail.`,
    { synced: { type: "boolean" }, detail: report });
  return { status: board.synced ? "draft-pr" : "blocked", stage: "Draft PR", url, detail: board.detail };
}
if (plan.existingDraftUrl) return syncDraft(plan.existingDraftUrl);
if (!plan.ready) return { status: "blocked", stage: "Plan", detail: plan.detail };

async function implement(task) {
  return worker("Implement", `${task}
Plan and worktree: ${plan.detail}
Verify this is the planned worktree before editing. ${project}
At the start of implementation recheck ownership, open issue and project status. Add the open
issue to the project if missing. A ready, explicitly selected issue can move from Backlog,
Ready or unset to In Progress. Reuse In Progress on a retry for this worktree. If another
worker owns it or it moved to In Review or Done, stop and report. Verify In Progress before
editing. Include the item URL, status and roadmap dates in your handoff.
Create or use the planned issue branch
from current upstream main. Preserve any unrelated work. Implement the issue, update affected
docs and commit. Bring the branch up to date before validation. Run all applicable project
checks and exercise the acceptance criteria. Report the commands, outcomes, and any missing
coverage. Return ready only for a clean issue branch with all required checks passing.
Return its branch name and full commit SHA (empty strings if unavailable).`,
    { ready: { type: "boolean" }, branch: { type: "string" }, sha: { type: "string" }, detail: report });
}

function review(build) {
  return worker("Review", `Independently read the issue and review the diff from upstream main
through ${build.sha} on ${build.branch}. Verify the actual worktree, SHA, criteria and check
evidence. Review only. Return approve, changes for actionable findings, or blocked if the
review could not be completed. Cite paths, observed behavior and validation gaps.
Plan: ${plan.detail}
Check relevant parent/dependency constraints from the plan and mention any scheduling
conflict in your findings. Keep the issue In Progress during internal review and fixes.
Implementation evidence: ${build.detail}`,
    { verdict: { enum: ["approve", "changes", "blocked"] }, detail: report });
}

let build = await implement("Implement the approved scope.");
for (let round = 0; ; round++) {
  if (!build.ready) return { status: "blocked", stage: "Implement", detail: build.detail };
  if (!/^[0-9a-f]{40,64}$/.test(build.sha) || !build.branch.startsWith(issue + "-")) {
    return { status: "blocked", stage: "Implement", detail: "Missing commit or issue branch.", build };
  }
  const result = await review(build);
  if (result.verdict === "approve") break;
  if (result.verdict === "blocked" || round === 1) {
    return { status: "blocked", stage: "Review", detail: result.detail, build };
  }
  log("One correction round, followed by validation and an independent review.");
  build = await implement(`Continue from ${build.sha} on ${build.branch}.
Address these review findings and repeat validation: ${result.detail}`);
}

const pr = await worker("Draft PR", `Publish only the reviewed commit ${build.sha} on
${build.branch}. Verify the remote repository, clean worktree, unchanged HEAD and that
current upstream main is an ancestor. If the branch changed or needs a rebase, stop for
fresh validation and review. Push the issue branch without force. Reuse an existing
matching draft PR if this step was retried. Otherwise create one targeting main.
Use the issue number in the English title and closing reference per CONTRIBUTING.md.
Include the validation evidence: ${build.detail}
Read the PR back to verify repository, base, head SHA and draft status. Return its URL.`,
  { published: { type: "boolean" }, detail: report, url: { type: "string" } });
if (!pr.published || !pr.url) return { status: "blocked", stage: "Draft PR", ...pr };
return syncDraft(pr.url);
