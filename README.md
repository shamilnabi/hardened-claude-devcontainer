# Hardened Claude DevContainer

A VS Code DevContainer configuration for running [Claude Code](https://claude.ai/claude-code) using a model on
[OpenRouter](https://openrouter.ai), with limits on what the agent can reach and change. It also
starts a PostgreSQL database with [pgvector](https://github.com/pgvector/pgvector) extension.


<p align="center">
  <img src="docs/banner-light.png" width="600px"/>
</p>


<div align="center">

[Overview](#overview) • [Requirements](#requirements) • [Quick Start](#quick-start) • [Using it as a template](#using-it-as-a-template) • [Limitations](#limitations) • [References](#references)

</div>

---


## Overview

- **Outbound network allowlist.** The DevContainer can reach a fixed list of hosts on HTTPS only:
  PyPI, the npm registry, OpenRouter and the hosts VS Code needs. Everything else is blocked,
  including SSH and connections to raw IP addresses. IPv6 traffic is blocked 
- **Filtered DNS.** A local resolver answers only for the allowed names, so data cannot leave
  hidden in DNS lookups of other names 
- **No general sudo.** The `vscode` user may run exactly one command as root: the script that
  applies the firewall. The base image's rule that allowed every command is removed 
- **Nothing else from the host is mounted.** No Docker socket, no SSH agent, no home folder 
- **API key from the keyring.** Before the container starts, the OpenRouter key is copied from the
  desktop keyring into a temporary env file, which is deleted once the container runs 
- **Less traffic.** Claude Code's telemetry, error reporting and auto-updates are switched off 
- **Database.** PostgreSQL 19 with pgvector runs next to the DevContainer. It is reachable only
  from inside the Docker network and is not published on the host 

## Requirements

- Linux / WSL with Docker
- VS Code with the "Dev Containers" extension
- `secret-tool` (Debian/Ubuntu package `libsecret-tools`) and a keyring such as GNOME Keyring

## Quick Start

1. Store your OpenRouter key in the keyring. You will be prompted for the key:

   ```sh
   secret-tool store --label="OpenRouter API key" openrouter api_key
   ```

2. Open the repository folder in VS Code and run **Dev Containers: Reopen in Container** 
3. In the container's terminal, run `claude` 

The container is ready when the start-up log ends with `Firewall configuration complete`. A short
test request to OpenRouter follows and prints the model's reply.

## Using it as a template

Copy the `.devcontainer` folder into your project and add `.devcontainer/.env` to your
`.gitignore`.

```
.devcontainer/
├── devcontainer.json    VS Code settings, model, environment variables
├── docker-compose.yml   DevContainer and PostgreSQL
├── Dockerfile           Python, Node.js, Claude Code, uv, firewall tools
├── init-env.sh          host: copies the API key from the keyring into .env
├── init-firewall.sh     firewall and DNS filter (runs as root in the container)
├── post-start.sh        container: deletes .env, applies the firewall, test request
└── initdb/              SQL statements run when the database is first created
```

Then adjust what differs between projects:

| What to change | Where |
| --- | --- |
| Hosts the container may reach | `ALLOWED_DOMAINS` in `init-firewall.sh` |
| Other Compose services the container may reach | `INTERNAL_DOMAINS` and `INTERNAL_PORTS` in `init-firewall.sh` |
| Model | `ANTHROPIC_MODEL` in `devcontainer.json` |
| Python version and system packages | `Dockerfile` |
| Database password | `docker-compose.yml` |

The firewall script is built into the image, so changes to it need a rebuild.

Useful commands inside the container:

```sh
sudo /usr/local/bin/init-firewall.sh   # apply the firewall again, for example after a host moved to new addresses
dig +short example.com                # prints nothing: names outside the allowlist do not resolve
```

The database is reachable as `postgres:5432` from the DevContainer, with user `postgres` and
password `postgres`. It is not reachable from the host. To use a database client on the host,
publish the port on the loopback interface in `docker-compose.yml`:

```yaml
ports:
  - "127.0.0.1:5432:5432"
```

## Limitations

This setup limits what an agent can do by mistake or under prompt injection. It is not sufficient for running an agent unsupervised, for example
with `claude --dangerously-skip-permissions`:

- **The agent can read the API key.** Claude Code needs it, so every process in the container has
  it. Use a key with a spending limit 
- **The firewall allows addresses, not host names.** The allowed hosts sit on shared content
  delivery networks, so other sites served from the same addresses are reachable too 
- **Addresses are resolved once, when the container starts.** If an allowed host moves to new
  addresses during a session, it becomes unreachable until you run the firewall script again 
- **Lookups of names under allowed domains still leave the container.**
- **Nothing is filtered before the firewall script runs.** The image build and any command that
  runs earlier during start-up, such as `postCreateCommand`, have full network access 
- **The project folder is mounted read-write.** The agent can change your working copy, including
  files that run on your host later, such as Git hooks 
- **Packages from PyPI and npm are allowed.** A malicious package runs with the agent's
  permissions 
- **Marketplace extensions may fail to install** while the firewall is active, because their
  download host is not on the allowlist. Install them from a VSIX file instead 
- **The database uses default credentials.** Change them before storing data you care about.
- **It shares the host kernel and has not been audited.** Test it in your environment before you
  rely on it 

Use the container only with repositories you trust, and keep the agent's permission prompts
switched on unless you have a reason not to.

## References

- [Dangerboxing: Claude Code in a Dev Container](https://davidbern.com/blog/2026/claude-code-dev-containers/)
  by David Bern. The starting point for this project's Dockerfile, Compose file and DevContainer
  settings 
- [Claude Code DevContainer reference](https://github.com/anthropics/claude-code/tree/main/.devcontainer)
  by Anthropic. The official example, from which the firewall script is derived 
- [Development containers](https://code.claude.com/docs/en/devcontainer) in the Claude Code
  documentation. Anthropic's guidance on permissions, network restrictions and organization policy
  in dev containers 
- [Claude Code integration](https://openrouter.ai/docs/cookbook/coding-agents/claude-code-integration)
  in the OpenRouter documentation. The environment variable setup for connecting Claude Code to
  OpenRouter 
- [Using AI coding agents](https://github.com/dunglas/symfony-docker/blob/main/docs/agents.md)
  in the symfony-docker repository. The approach of a filtering DNS resolver in front of Docker's
  resolver, which the DNS filter in this project follows 
