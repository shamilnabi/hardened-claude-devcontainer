FROM mcr.microsoft.com/devcontainers/python:3.15-trixie

# Claude Code release to install: a version number (for example 2.1.346), "latest" or "stable"
ARG CLAUDE_CODE_VERSION=latest

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Firewall tools (ip6tables-restore is part of the iptables package)
    iptables \
    ipset \
    iproute2 \
    dnsutils \
    dnsmasq \
    sudo \
    curl \
    ca-certificates \
    # Build tools for compiling packages
    build-essential \
    pkg-config \
    # PostgreSQL client and dev headers
    postgresql-client \
    libpq-dev \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Install Node.js 26
RUN curl -fsSL https://deb.nodesource.com/setup_26.x -o /tmp/nodesource_setup.sh \
    && bash /tmp/nodesource_setup.sh \
    && apt-get install -y nodejs \
    && apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/nodesource_setup.sh
# Install pnpm globally
RUN npm install -g pnpm

# Persist bash history
RUN SNIPPET="export PROMPT_COMMAND='history -a' && export HISTFILE=/commandhistory/.bash_history" \
    && mkdir /commandhistory \
    && touch /commandhistory/.bash_history \
    && chown -R vscode /commandhistory \
    && echo "$SNIPPET" >> /home/vscode/.bashrc

# Create Claude config directory with correct ownership (for auth persistence)
RUN mkdir -p /home/vscode/.claude \
    && chown -R vscode:vscode /home/vscode/.claude

USER vscode
# Install Claude Code. Auto-updates are disabled in devcontainer.json, so this
# version stays until the image is rebuilt.
RUN curl -fsSL https://claude.ai/install.sh -o /tmp/install-claude.sh \
    && bash /tmp/install-claude.sh "$CLAUDE_CODE_VERSION" \
    && rm /tmp/install-claude.sh

# Install uv (Python package manager) for vscode user
RUN curl -LsSf https://astral.sh/uv/install.sh -o /tmp/install-uv.sh \
    && sh /tmp/install-uv.sh \
    && rm /tmp/install-uv.sh

ENV PATH="/home/vscode/.local/bin:$PATH"

# Copy and set up firewall script
USER root
COPY init-firewall.sh /usr/local/bin/init-firewall.sh

# The base image gives the vscode user passwordless sudo for every command
# (/etc/sudoers.d/vscode). Remove that rule: otherwise the agent could delete
# the firewall rules itself.
RUN rm -f /etc/sudoers.d/vscode \
    && chmod 0755 /usr/local/bin/init-firewall.sh \
    && echo "vscode ALL=(root) NOPASSWD: /usr/local/bin/init-firewall.sh" > /etc/sudoers.d/vscode-firewall \
    && chmod 0440 /etc/sudoers.d/vscode-firewall \
    && visudo -cf /etc/sudoers.d/vscode-firewall

# Fail the build unless sudo is limited to the firewall script.
RUN if runuser -u vscode -- sudo -n -l 2>&1 | grep -qE 'NOPASSWD: *ALL'; then \
        echo 'ERROR: vscode still has unrestricted sudo'; exit 1; \
    fi

USER vscode