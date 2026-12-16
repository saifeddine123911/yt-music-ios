# My Music: iPhone app

Your own iPhone app. Paste a YouTube link, and it downloads the audio with the cover, then plays it, all on the phone. It also plays in the background and from the Lock Screen.

The PC is only used to build and install the app. The app needs iOS 17 or newer (Settings → General → About → iOS Version).

## Update the app (when you already have the GitHub repository)

1. Unzip the new `yt-music-ios.zip` over the old `C:\Users\COBCO\Downloads\yt-music-ios` folder and replace all files.
2. In PowerShell:

```
cd C:\Users\COBCO\Downloads\yt-music-ios
git add .
git commit -m "Red design with animations"
git push
```

3. Download the new **MyMusic-ipa** from GitHub **Actions**, then install it with Sideloadly. **Don't delete the old app first**, or your songs will be deleted.

## A. Build the app (free, on GitHub)

1. Create a free account on https://github.com.
2. Click **New repository**, name it `yt-music-ios`, choose **Private**, and click **Create repository**. Don't add a README.
3. Unzip `yt-music-ios.zip` into `C:\Users\COBCO\Downloads\yt-music-ios`.
4. Open PowerShell and run these commands. Replace `YOUR-USERNAME` with your GitHub username.

```
cd C:\Users\COBCO\Downloads\yt-music-ios
git init
git add .
git commit -m "My Music iPhone app"
git branch -M main
git remote add origin https://github.com/YOUR-USERNAME/yt-music-ios.git
git push -u origin main
```

If `git` is not found, run `winget install Git.Git`, then close and reopen PowerShell. When you push, a browser window asks you to sign in to GitHub.

5. On GitHub, open your repository → **Actions** tab. "Build iPhone app" starts by itself and takes about 5 to 10 minutes.
6. When it has a green check, click it. Under **Artifacts**, download **MyMusic-ipa**. Unzip it to get `MyMusic.ipa`.

If it shows a red ✗, open it and click **Show errors**. Copy the lines and send them to Claude.

## B. Install it on the iPhone (Sideloadly)

1. Install **iTunes** from apple.com: https://www.apple.com/itunes/download/win64. Sideloadly does not work with the Microsoft Store version. If Sideloadly asks for iCloud, install iCloud from Apple's website too.
2. Install **Sideloadly** from https://sideloadly.io.
3. Connect the iPhone with a cable. Unlock it and tap **Trust**.
4. Open Sideloadly. Drag `MyMusic.ipa` into it, type your Apple ID email, and click **Start**. Then enter your password and the 6-digit code.
5. On the iPhone, go to **Settings → General → VPN & Device Management**, tap your Apple ID, then tap **Trust**.
6. Go to **Settings → Privacy & Security → Developer Mode**, turn it **on**, and restart the iPhone. When the iPhone asks, tap **Turn On**.
7. Open **My Music**.

### Every 7 days

With a free Apple ID, Apple stops the app after 7 days. To renew it, connect the iPhone, open Sideloadly, and click **Start** again with the same `MyMusic.ipa`. **Don't delete the app first**, or your songs will be deleted. A paid Apple Developer account ($99 a year) makes the app last 1 year instead.

## C. Use it (only the phone)

- **Download a song:** in YouTube, tap **Share → Copy link**. Open My Music, tap the paste button, and the download starts. Keep the app open until it finishes.
- **Play:** tap a song. Tap the bar at the bottom for the full player. It has shuffle and repeat, and works on the Lock Screen and in the background.
- **Search, delete, rename:** use the search bar. Swipe left to delete, or press and hold a song for more options.
- **Old songs:** use **⋯ → Import from Files** to add songs you saved before, for example from **Files → Downloads**.
- **Your files:** in the Files app, go to **On My iPhone → My Music**.

### Optional: download straight from YouTube's Share button

Create a Shortcut once:

1. Open **Shortcuts** and tap **+**. Name it **Add to My Music**.
2. Tap the **ⓘ** (info) button and turn on **Show in Share Sheet**.
3. Add the action **URL Encode** and set its input to **Shortcut Input**.
4. Add the action **Text** and type `ytmusicapp://add?url=`, then insert the **URL Encoded Text** variable right after it.
5. Add the action **Open URLs**, using the **Text** from step 4.

Now in YouTube: **Share → More → Add to My Music**. My Music opens and downloads the song.

## Fix problems

| Problem | Fix |
|---|---|
| A download fails | Tap it to try again. If YouTube changed something, go to GitHub → **Actions** → **Build iPhone app** → **Run workflow**. This builds a new `.ipa` with the latest YouTube fix. Install it with Sideloadly (no need to delete the app). |
| The app doesn't open after a few days | The 7 days are over. Run Sideloadly again (see "Every 7 days"). |
| "Untrusted Developer" | Do step B5 again. |
