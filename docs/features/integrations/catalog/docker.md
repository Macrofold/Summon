# Docker · My local service stack

A builder returning to an IDE wants to know whether the database, cache and web service are actually running. During a demo, they want the relevant container logs one click away without leaving a privileged control panel floating on screen.

## Set up the card

Choose Docker Desktop as the external client. In macOS Direct or Windows, optionally bind an explicitly authorized local engine and choose a Compose project/service or a specific container. Native inspection is read-only in Summon. Explain during setup that the engine connection itself can carry broad machine privileges. The App Store edition offers the Desktop handoff only. Missing Docker Desktop offers setup guidance.

## Using the card

A service tile shows project, service, running/total instance count and health if the engine reports a health check. Expanding shows individual instances, last observed state and named port mappings. Pin the service to follow replacements or pin an individual instance to investigate a fixed ID. **Open Docker Desktop** brings the app forward for logs, restarts and the full container inspector. If no direct resource navigation is available, name the selected project/container so the user can find it.

## Output and exceptions

**Use as output** on a native card captures the user-selected names and observed states. It excludes environment variables, logs and mount contents. When the engine stops, mark the connection unavailable instead of treating every service as stopped. Match a recreated container only on a service-scoped card. App-only handoff has no native inventory or output.

## Worked checks

- A Compose rebuild replaces the web container. The service pin shows the replacement on refresh. A container-specific pin identifies the original as gone.
- In the App Store edition the same shared card preserves its saved target, offers the Desktop handoff and does not request socket access.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Docker Desktop Containers view](https://docs.docker.com/desktop/use-desktop/container/) · [Docker daemon access](https://docs.docker.com/engine/security/protect-access/)
