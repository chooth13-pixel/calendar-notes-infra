# Values shown after an apply. Show one again any time with `terraform output <name>`.

output "deploy_key_public" {
  description = "The deploy key's public half. Add it on GitHub, in the calendar-notes-gitops repo's Settings, then Deploy keys, with write access off. Until then the sync agent can't read the repo."
  value       = tls_private_key.deploy.public_key_openssh
}
