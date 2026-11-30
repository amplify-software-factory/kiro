---
inclusion: auto
name: deployment
description: Branches, environments (main, prod, sandbox), Amplify apps and console, amplify.yml, secrets and SSM, releases, platform-config publishing, first deploy, verify, teardown. Load before touching any of these, or answering a question about them.
---
# Deployment
Source: `backend/docs/deployment/` and `web/docs/deployment/`. Per task, read (skip a file the repo doesn't have yet):
```
stand up / replace environments    backend/docs/deployment/setup.md, then web/docs/deployment/setup.md
failed build / bad environment     backend/docs/deployment/diagnose.md, web/docs/deployment/diagnose.md
secrets, console variables         backend/docs/deployment/secrets.md
before launch                      backend/docs/deployment/launch-checklist.md
delete an app or branch            backend/docs/deployment/teardown.md
web build pipeline, release        web/docs/deployment/README.md
```
The branch is the environment: `main` and `prod` deploy from their branch; feature branches never deploy.
