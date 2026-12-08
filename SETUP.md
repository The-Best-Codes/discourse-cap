# Setup

## 1. Set up Cap

Follow the [Cap quickstart](https://trycap.dev/guide/) to run a Cap server and create a site key. You'll need:

- the **endpoint**: `https://<your-cap-server>/<site-key>/`
- the site key's **secret** (not your `ADMIN_KEY`)

## 2. Install the plugin

Add it to `/var/discourse/containers/app.yml`:

```yml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/discourse/docker_manager.git
          - git clone https://github.com/The-Best-Codes/discourse-cap.git
```

Then rebuild:

```bash
cd /var/discourse && ./launcher rebuild app
```

## 3. Configure

In **Admin → Plugins → discourse-cap → Settings**, set `cap endpoint` and `cap secret`, then turn on `cap enabled`.

## Settings

| Setting                       | Default         | What it does                                                                     |
| ----------------------------- | --------------- | -------------------------------------------------------------------------------- |
| `cap protect signup`          | on              | Account creation                                                                 |
| `cap protect login`           | on              | Password login, login links, and login codes                                     |
| `cap protect forgot password` | on              | Password reset emails                                                            |
| `cap protected routes`        | empty           | Extra routes, see below                                                          |
| `cap skip trust level`        | 1               | Users at or above this trust level skip the extra routes (staff always skip)     |
| `cap show widget`             | on              | Shows the checkbox on the signup and login forms; otherwise Cap solves invisibly |
| `cap widget script url`       | jsDelivr 0.1.65 | Point it at your own copy to self-host the widget                                |
| `cap fail open`               | off             | Lets requests through while the Cap server is unreachable                        |

### Extra routes

Add one rule per line: `METHOD /path`, `/path` (any method except GET), or `controller#action`. `*` is a wildcard.

| Rule                 | Protects                                  |
| -------------------- | ----------------------------------------- |
| `POST /posts`        | New topics, replies, and private messages |
| `POST /invites`      | Invites                                   |
| `POST /post_actions` | Likes and flags                           |
| `PUT /u/*`           | Profile edits                             |

GET requests (page views) are never challenged.

### Styling

Override [Cap's CSS variables](https://trycap.dev/guide/widget.html#styling) in a theme component:

```css
.discourse-cap cap-widget {
  --cap-widget-width: 100%;
}
```

## Troubleshooting

- **Every attempt fails:** check that `cap secret` is the site key's secret and that `cap endpoint` ends with `/<site-key>/`. The Discourse server must also be able to reach that URL. Look for `[discourse-cap]` in **Admin → Logs → Error Logs**.
- **Invisible solves fail:** the Cap site key may require an interaction. Keep `cap show widget` on, or turn that requirement off in Cap.
- **Locked out:**

  ```bash
  cd /var/discourse && ./launcher enter app
  rails runner "SiteSetting.cap_enabled = false"
  ```
