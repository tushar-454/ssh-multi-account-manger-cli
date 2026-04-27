# SSH Multi Account Manager CLI

Interactive Bash tool to create, update, and delete SSH identities for multiple Git accounts (GitHub/GitLab) from one machine.

It manages:

- SSH key files in `~/.ssh`
- SSH host alias blocks in `~/.ssh/config`
- Safe rollback behavior if the script is interrupted

---

## What This Script Is

`script.sh` is a guided CLI assistant for people who work with multiple Git accounts, for example:

- personal GitHub account
- work GitHub account
- a GitLab account

Instead of manually editing `~/.ssh/config` and generating keys by hand each time, this script does it in one guided flow.

---

## Main Features

- **Create a new SSH identity (`new`)**
    - Generates a new ed25519 key.
    - Adds key to `ssh-agent`.
    - Prints public key so you can add it to GitHub/GitLab.
    - Appends a matching `Host` block in `~/.ssh/config`.

- **Update an existing identity (`update`)**
    - Lets you replace an old key with a newly generated one.
    - Lets you rename key file, host alias, and hostname.
    - Removes old config block, writes updated block.
    - Tests connection using the new alias.

- **Delete an identity (`delete`)**
    - Deletes selected private/public key files.
    - Removes matching `Host` block from `~/.ssh/config`.
    - Removes key from `ssh-agent` (if loaded).

- **Automatic rollback on interrupt (`Ctrl+C` / `TERM`)**
    - Restores `~/.ssh/config` from backup.
    - Cleans up newly generated key when appropriate.

- **Clear confirmation prompts**
    - You must confirm important actions before final changes.

---

## How It Works (High Level)

1. Ensures `~/.ssh` exists with secure permissions.
2. Uses `~/.ssh/config` as the main config file.
3. Creates a backup `~/.ssh/config.bak` before major edits.
4. Prompts you for mode: `new`, `update`, or `delete`.
5. Executes the flow for your chosen mode.
6. Prints resulting SSH config and status messages.

---

## Requirements

You need these tools available in your shell:

- `bash`
- `ssh-keygen`
- `ssh-agent`
- `ssh-add`
- `awk`

On Windows, run this in:

- Git Bash, or
- WSL

---

## File Paths Used

- SSH directory: `~/.ssh`
- SSH config: `~/.ssh/config`
- Config backup: `~/.ssh/config.bak`

---

## Usage

Run the script:

```bash
./script.sh
```

You will be asked:

```text
Mode (new / update / delete):
```

Choose one mode and follow prompts.

---

## Mode Details

### 1) `new` mode

Use this when you want to add a completely new SSH account identity.

You will enter:

- email for key comment
- SSH key file name (example: `id_ed25519_work`)
- host alias (example: `github-work`)
- hostname (`github.com` or `gitlab.com`)

What the script does:

1. Generates key pair:
    - `~/.ssh/<key_name>`
    - `~/.ssh/<key_name>.pub`
2. Sets private key permission to `600`.
3. Starts `ssh-agent` and adds key.
4. Displays public key for copy/paste into Git provider.
5. After confirmation, appends config block:

```sshconfig
Host <host_alias>
	HostName <host_name>
	User git
	IdentityFile ~/.ssh/<key_name>
```

6. Tests connection with:

```bash
ssh -T git@<host_alias>
```

Example clone format after success:

```bash
git clone git@<host_alias>:username/repo.git
```

---

### 2) `update` mode

Use this when an existing SSH identity should be replaced/rotated.

You will enter:

- existing key name
- new key name (or press Enter to keep same name)
- email for new key
- new host alias (or Enter to keep current)
- new hostname (or Enter to keep current)

What the script does:

1. Finds existing host alias/hostname using the old key.
2. Shows a change summary and asks for confirmation.
3. Backs up current config.
4. Removes old host block (if found).
5. Deletes old key files.
6. Generates new key and adds it to `ssh-agent`.
7. Shows new public key for GitHub/GitLab.
8. After confirmation, appends updated host block.
9. Tests SSH using the new alias.

Note:

- If you press Enter at optional prompts, old values are kept.

---

### 3) `delete` mode

Use this when you want to remove an SSH identity entirely.

You will enter:

- key name to delete
- confirmation word: `YES`

What the script does:

1. Shows exactly what will be removed.
2. Backs up config.
3. Removes matching host block (if present).
4. Deletes private/public key files.
5. Attempts to remove key from `ssh-agent`.
6. Prints resulting SSH config.

Safety:

- Delete only proceeds if you type `YES` exactly.

---

## Rollback and Safety Behavior

- On interrupt (`Ctrl+C` or `TERM`), script attempts rollback:
    - restore previous `~/.ssh/config`
    - remove newly generated key when needed

- On manual abort at provider-confirmation steps (not interrupt):
    - config is restored from backup
    - generated key may be kept intentionally (script tells you where)

---

## End-to-End Run Example (Download + Permission + Run)

### Option A: you already cloned the repository

```bash
cd ssh-multi-account-manger-cli
chmod +x script.sh
./script.sh
```

### Option B: one-shot setup from GitHub

```bash
git clone <YOUR_REPO_URL>
cd ssh-multi-account-manger-cli
chmod +x script.sh
./script.sh
```

Then choose mode:

```text
new
```

or

```text
update
```

or

```text
delete
```

---

## Example: Typical `new` Flow

```text
Mode (new / update / delete): new
Enter email: you@company.com
Enter SSH key name: id_ed25519_company
Enter host alias: github-company
Enter hostname (github.com / gitlab.com): github.com
```

After script prints your public key:

1. Copy key.
2. Add it to GitHub/GitLab SSH keys page.
3. Return and press `Y`.

Then clone with:

```bash
git clone git@github-company:username/repo.git
```

---

## Troubleshooting

- **`Permission denied (publickey)` when testing/cloning**
    - Verify key was added to provider account.
    - Verify alias and hostname in `~/.ssh/config`.
    - Run `ssh-add -l` to confirm key is loaded.

- **Script not executable**
    - Run `chmod +x script.sh`.

- **Wrong shell on Windows**
    - Use Git Bash or WSL instead of CMD/PowerShell for this script.

---

## Important Notes

- This script edits your real SSH config and key files in `~/.ssh`.
- Always review prompts before confirming destructive actions.
- Keep backups of important keys outside your machine when needed.

---

## How to Update This Project

If you already cloned this repository, update to the latest version with:

```bash
cd ssh-multi-account-manger-cli
git pull origin main
chmod +x script.sh
./script.sh
```

If your default branch is not `main`, replace it with your branch name (for example `master`).

---

## License

This project is open source under the **MIT License**.

See the [LICENSE](LICENSE) file for full terms.

---

## Contributions Are Welcome

This project is open for contribution.

You can help by:

- improving script safety and edge-case handling
- improving prompts and user experience
- improving README clarity and examples
- fixing bugs and proposing new features

Simple contribution flow:

1. Fork the repository.
2. Create a feature branch.
3. Make your changes.
4. Test the script in Git Bash or WSL.
5. Open a Pull Request with a clear explanation.

Please keep changes focused and include documentation updates when behavior changes.
