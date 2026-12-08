# Vercel · The exact preview for a branch

A designer wants the current preview for a branch while working in Figma. The developer shipping a fix wants to see whether the latest build finished without sending the team yesterday’s preview.

## Set up the card

Choose account, team, project and target environment. For a preview card, choose a branch or pin an immutable deployment. Project and environment appear alongside the card title. Duplicate branch names in different projects remain separate targets.

## Using the card

The tile shows branch, environment, revision if reported, build state and last check. Expand to inspect recent deployments with creation times and distinguish a branch alias from a deployment-specific URL. **Open preview** opens the selected ready deployment. **Open deployment** opens Vercel build detail, including logs and management actions. Pin a branch to follow later builds, or pin one deployment for a reproducible review. Changes of mode require a visible selection.

## Output and exceptions

**Use as output** offers project, environment, deployment ID, state and the deployment-specific URL when Vercel provides one without an embedded credential. A protected preview preserves the project’s access controls. The card never generates bypass links. When a new build is queued or fails, label any older ready deployment **Previous ready preview** and offer it explicitly. Deployment readiness alone does not establish production traffic or a passing review.

## Worked checks

- A new branch build fails while an earlier one is ready. Clicking **Open previous preview** opens the earlier revision with its label intact.
- A teammate follows a protected link without permission. They receive Vercel’s sign-in or access screen. Copying the link does not make the preview public.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Vercel deployments](https://vercel.com/docs/rest-api/deployments/list-deployments)
