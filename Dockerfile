FROM ghcr.io/astral-sh/uv:latest AS uv
FROM debian:trixie-slim AS kiko

# the slim base leaves out `ca-certificates` (every download below needs
# it), `xz-utils` (postgrest ships a .tar.xz) and `procps` (ps, pkill),
# so those are installed explicitly rather than hoped for.
#
# `update` and `install` in one layer: `apt-get update` exits 0 even when
# every index fetch fails, so a separate layer would cache an empty index.
RUN DEBIAN_FRONTEND=noninteractive apt-get update --error-on=any \
    && DEBIAN_FRONTEND=noninteractive apt-get install --yes \
        ca-certificates curl git jq procps ripgrep xz-utils \
        nginx postgresql \
        kustomize skopeo
RUN curl -fsSL https://pb33f.io/wiretap/install.sh | bash

# install postgrest
ARG POSTGREST_VERSION=13.0.8
RUN curl -fsSL "https://github.com/PostgREST/postgrest/releases/download/v${POSTGREST_VERSION}/postgrest-v${POSTGREST_VERSION}-ubuntu-aarch64.tar.xz" | tar xJ -C /usr/local/bin postgrest

# install croc
ARG CROC_VERSION=11.6.6
RUN curl -fsSL "https://github.com/schollz/croc/releases/download/v${CROC_VERSION}/croc_v${CROC_VERSION}_Linux-ARM64.tar.gz" | tar xz -C /usr/local/bin croc

# set up user and workspace
ARG USER=kiko
ARG WORK=/workspace
RUN useradd --create-home --shell /bin/bash ${USER}
RUN mkdir -p ${WORK}
RUN chown ${USER}:${USER} ${WORK}

# postgresql setup to run cluster using `pg_ctlcluster 17 main start`
# (trixie ships 17; the number has to match what `postgresql` pulled in)
ARG POSTGRES_VERSION=17
RUN usermod -aG ssl-cert ${USER}
RUN chown -R ${USER}:${USER} /etc/postgresql /var/*/postgresql
RUN sed -i 's/peer$/trust/' /etc/postgresql/${POSTGRES_VERSION}/main/pg_hba.conf
ENV PGUSER=postgres
ENV PGDATABASE=postgres

USER ${USER}
WORKDIR ${WORK}
ENV PATH="/home/${USER}/.local/bin:${PATH}"

# `uv`, python & tools
COPY --from=uv /uv /uvx /usr/local/bin
RUN uv python install --default 3.14
RUN uv tool install editorconfig-checker
RUN uv tool install lefthook
RUN uv tool install ruff
RUN uv tool install tox
RUN uv tool install yamllint
RUN uv tool install yq

# install claude code
RUN curl -sSL https://claude.ai/install.sh | bash
RUN ln -sf /home/${USER}/.claude/claude.json /home/${USER}/.claude.json

ENTRYPOINT ["claude"]
