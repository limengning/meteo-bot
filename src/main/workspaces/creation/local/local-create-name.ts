import { WorktreeCreateCollisionError } from '../../../../shared/new-workspace/worktree-create-collision'
import { isGeneratedWorktreeCreateName } from '../../../../shared/new-workspace/worktree-create-retry-policy'
import { createRetiredNameLookup } from '../../../../shared/worktree/naming/retired-name-registry'
import type { BranchConflictKind } from '../../../git/refs/resolution/repo-branch-conflict'
import { resolveCandidateBranchConflict, resolveCreateBranchName } from '../worktree-create-branch'
import {
  getBranchNameOverrideCandidate,
  getGeneratedWorktreeCreateCandidate,
  getSuffixAfterHighestTakenBranch,
  getWorktreeCreateCandidate,
  WORKTREE_CREATE_MAX_SUFFIX_ATTEMPTS
} from '../worktree-create-candidates'
import { exactNameTakenError } from '../worktree-create-exact-name'
import { getRetiredNameRegistryForRepo } from '../../removal/retirement/worktree-name-retirement'
import { assertNoPendingWorktreeRemovalConflict } from '../../removal/worktree-removal-table'
import type { LocalCreateBase } from './local-create-base'
import { localCreatePath, type LocalWorktreeCreate } from './local-create-context'
import type { ReusedBranch } from './local-create-reused-branch'

export type LocalCreateName = {
  requestedName: string
  sanitizedName: string
  branchName: string
  worktreePath: string
  checkoutExistingBranch: boolean
}

export async function assertNoPendingRemovalOfLocalCreate(
  create: LocalWorktreeCreate,
  username: string,
  branchSettings: LocalWorktreeCreate['settings'],
  workspaceRoot: string
): Promise<void> {
  const { args, repo } = create
  if (args.nameWasGenerated === true && !args.branchNameOverride) {
    return
  }
  assertNoPendingWorktreeRemovalConflict(repo.path, {
    worktreePath:
      args.nameWasGenerated === true
        ? undefined
        : localCreatePath(create, workspaceRoot, create.sanitizedName),
    branch:
      args.branchNameOverride ||
      (await resolveCreateBranchName(
        repo.path,
        undefined,
        create.branchSafeName,
        branchSettings,
        username,
        create.gitOptions
      ))
  })
}

export function shouldRetireLocalCreateName({ args, sanitizedName }: LocalWorktreeCreate): boolean {
  return args.nameWasGenerated === true && isGeneratedWorktreeCreateName(sanitizedName)
}

/** Tries name candidates in order until one has a free branch and a claimed path. */
export async function resolveLocalCreateName(
  create: LocalWorktreeCreate,
  {
    username,
    branchSettings,
    base,
    reusedBranch,
    claimPath
  }: {
    username: string
    branchSettings: LocalWorktreeCreate['settings']
    base: LocalCreateBase
    reusedBranch: ReusedBranch | null
    /** Synchronous, so no other create can take the path between its check and its claim. */
    claimPath: (sanitizedName: string) => string | null
  }
): Promise<LocalCreateName> {
  const { args, repo, store, settings, gitOptions, sanitizedName, branchSafeName } = create
  const shouldRetireGeneratedName = shouldRetireLocalCreateName(create)
  const exactName = args.branchIntent === 'create-exact'
  let branchName = ''
  let adoptedBranch: string | null = null
  const taken: { conflict: BranchConflictKind | null } = {
    conflict: null
  }

  const resolved = await create.timing.time('resolve_name', async () => {
    const retiredNameRegistry = shouldRetireGeneratedName
      ? await getRetiredNameRegistryForRepo(store, repo, store.getRepos(), settings)
      : null
    const isRetiredName = retiredNameRegistry ? createRetiredNameLookup(retiredNameRegistry) : null
    const maxAttempts =
      shouldRetireGeneratedName || reusedBranch || args.branchNameOverride
        ? WORKTREE_CREATE_MAX_SUFFIX_ATTEMPTS
        : WORKTREE_CREATE_MAX_SUFFIX_ATTEMPTS * 2
    // Existing review branches need matching branch/path suffixes rather than blocking creation.
    for (let suffix = 1, attempts = 0; attempts < maxAttempts; suffix += 1) {
      if (exactName && suffix > 1) {
        throw exactNameTakenError(args.name)
      }
      if (attempts === WORKTREE_CREATE_MAX_SUFFIX_ATTEMPTS) {
        suffix = await getSuffixAfterHighestTakenBranch(
          repo.path,
          branchName,
          suffix - 1,
          gitOptions
        )
      }
      const candidate = shouldRetireGeneratedName
        ? getGeneratedWorktreeCreateCandidate(
            sanitizedName,
            suffix,
            retiredNameRegistry?.exhaustedTiers
          )
        : getWorktreeCreateCandidate(sanitizedName, suffix)
      if (isRetiredName?.(candidate)) {
        continue
      }
      attempts += 1
      const names = {
        requestedName:
          !shouldRetireGeneratedName && args.name.trim()
            ? getWorktreeCreateCandidate(args.name, suffix)
            : candidate,
        sanitizedName: candidate
      }
      if (reusedBranch) {
        const worktreePath = claimPath(candidate)
        if (worktreePath) {
          return { ...names, ...reusedBranch, worktreePath }
        }
        continue
      }

      const spellBranchName = (prefixSettings: LocalWorktreeCreate['settings']) =>
        resolveCreateBranchName(
          repo.path,
          adoptedBranch ?? getBranchNameOverrideCandidate(args.branchNameOverride, suffix),
          shouldRetireGeneratedName
            ? candidate
            : getWorktreeCreateCandidate(branchSafeName, suffix),
          prefixSettings,
          username,
          gitOptions
        )
      branchName = await spellBranchName(branchSettings)
      // Explicit branch selections retain the adoption-first path.
      const resolvedBranch = await resolveCandidateBranchConflict({
        repoPath: repo.path,
        branchName,
        configuredBranchName:
          branchSettings === settings ? branchName : await spellBranchName(settings),
        baseBranch: base.remoteTrackingBase ? base.remoteTrackingBase.ref : base.baseBranch,
        exactName,
        preferExistingBranch: Boolean(args.branchNameOverride || adoptedBranch),
        allowImplicitReuse: args.branchIntent !== 'create-new' && !exactName,
        gitOptions
      })
      branchName = resolvedBranch.branchName
      taken.conflict = resolvedBranch.conflict
      const { checkoutExistingBranch } = resolvedBranch
      if (checkoutExistingBranch) {
        // Path retries must retain the adopted branch.
        adoptedBranch ??= branchName
      }
      if (taken.conflict) {
        continue
      }

      const worktreePath = claimPath(candidate)
      if (worktreePath) {
        return { ...names, branchName, worktreePath, checkoutExistingBranch }
      }
    }
    return null
  })
  if (resolved) {
    return resolved
  }

  const branchConflictSubject = args.branchNameOverride ? 'branch name' : 'worktree name'
  if (taken.conflict) {
    throw new WorktreeCreateCollisionError(
      `Branch "${branchName}" already exists ${taken.conflict === 'local' ? 'locally' : 'on a remote'}. Pick a different ${branchConflictSubject}.`
    )
  }
  throw new Error(
    `Could not find an available worktree name for "${sanitizedName}". Pick a different worktree name.`
  )
}
