# Docker · My local service stack

A builder returning to an IDE wants to know whether the database, cache and web service are actually running. During a demo, they want the relevant container logs one click away without leaving a privileged control panel floating on screen.

## Set up the card

Choose **Open Docker Desktop** to see containers, logs and controls. This is the default and the only App Store route. On macOS Direct or Windows, an existing connection with verified read-only inventory permissions may also supply a native Compose service or container view. An ordinary unrestricted daemon socket stays a Desktop handoff. Summon asks for no host-control privileges to display a running count. If Desktop is absent, offer its setup page.

## Using the card

A service tile shows project, service, running/total instance count and health if the engine reports a health check. Expanding shows individual instances, last observed state and named port mappings. Pin the service to follow replacements or pin an individual instance to investigate a fixed ID. **Open Docker Desktop** brings the app forward for logs, restarts and the full container inspector. If no direct resource navigation is available, name the selected project/container so the user can find it.

## Output and exceptions

**Use as output** on a native card captures the user-selected names and observed states. It excludes environment variables, logs and mount contents. When the engine stops, mark the connection unavailable instead of treating every service as stopped. Match a recreated container only on a service-scoped card. App-only handoff has no native inventory or output.

## Worked checks

- A Compose rebuild replaces the web container. The service pin shows the replacement on refresh. A container-specific pin identifies the original as gone.
- In the App Store edition the same shared card preserves its saved target, offers the Desktop handoff and does not request socket access.

[Docker Desktop Containers view](https://docs.docker.com/desktop/use-desktop/container/) · [Docker daemon access](https://docs.docker.com/engine/security/protect-access/) · [Engine authorization scopes](https://docs.docker.com/engine/extend/plugins_authorization/)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)
