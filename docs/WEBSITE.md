# The website

`kaptajnkasper.net` is a WordPress site on Hetzner web hosting. It is not on the VM, and
nothing in this repo deploys it. It is edited through WordPress's own API.

**Changes are live at once: there is no dev or preprod.** Show the exact change and get a
yes before publishing.

## Access

The API is `https://kaptajnkasper.net/wp-json/wp/v2/`. Claude sessions log in with an
application password, saved as a network secret in the cloud environment. It is added to
requests automatically, so send no login yourself. Never put it in git or in a chat.

Check that it works: `curl https://kaptajnkasper.net/wp-json/wp/v2/users/me`

To stop access, revoke the application password on the user's profile in WordPress.

## Changing the front page

The front page is page 115, in Danish. Its "Produkter" list links to the apps.

1. Read it with `GET pages/115?context=edit` and keep a copy. The text is in `content.raw`.
2. Change only what is needed, and keep the `<!-- wp:… -->` comments: they are the blocks
   the WordPress editor works with.
3. Send the whole text back with `POST pages/115` and `{"content": "…"}`.
4. Look at the live page at phone and desktop sizes.

To undo, restore an earlier version from the page's revisions in WordPress.

When an app opens to everyone, add it to "Produkter" with the Danish name and description
it uses itself. Home Keeper is not listed, because it needs an invitation.
