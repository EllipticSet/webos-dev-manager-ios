# Changelog

## 1.6.0

### Added
- **Russian**: the whole app is available in Russian, including error messages, Developer Mode setup and the permission prompts. It follows the language set on the device, or the one chosen for Dev Manager in Settings › Apps. App names and descriptions from repositories, and messages from the TV, stay as their source provides them. Thanks to the webOS Forums community for asking for it.
- Dev Manager is now an iPad app: it fills the display in every orientation, with the TV's screens, Certificates and Settings in a sidebar, open in portrait too. In a narrow window it uses the same tab bar as on iPhone.
- The passcode can be typed on a hardware keyboard.
- **Several windows** on iPad and iPhone Duo, each with its own TV, screen, terminals and operations. Open one with New Window in the menu at the top of the sidebar or in the top-left menu, or touch and hold a TV in Manage TVs and choose Open in New Window. The passcode locks and unlocks all of them together, and the ones you're not using stay covered in the app switcher.
- **Menu bar and keyboard shortcuts** on iPad: ⌘1–5 for the TV's screens, ⌘T for a new terminal, ⌘R to refresh Apps, Files and Info, ⌘O to install an IPK, ⇧⌘U to upload, ⇧⌘N for a new folder, and ⌘+ and ⌘− for the size of the terminal's text.
- **Drag and drop**: drop IPKs on Apps to install them and files on Files to upload them to the open folder, or drag a file from Files to another app.
- A TV can be added by its hostname, such as lgwebostv.local, as well as by its IP address. If the name can't be found on the network, the message says so. In a pasted link, only the address is kept.
- With more than one TV, switch between them from the top of the sidebar or from the top-left menu.
- Terminal's text size can be changed in Settings, and is larger to begin with.
- In a wide window, Apps shows an app's details beside the list, and Files those of a file.
- With iPhone Duo held like a book, Apps, Files and Terminal use one half for the list and the other for its contents, and the keys above Terminal's keyboard stay off the fold.
- Remove TV at the bottom of a TV's settings. TVs, certificates and crash reports can also be removed by touching and holding them.
- When a TV's identity has changed, the message has a button that opens that TV's settings.

### Changed
- Installations, transfers and other operations no longer block the app. Their progress shows at the bottom of the screen, and those started meanwhile wait for their turn, also when another window is working on the same TV. If one is for another TV than the one on screen, its name is shown too.
- What an operation ends with, such as a downloaded file, a screenshot or an error, appears also if you've moved to another screen, and waits for an open sheet to close.
- Sending a certificate to a TV shows its progress at the bottom of the certificate's page instead of covering it.
- iOS can let installations, uploads and downloads finish after you leave the app, with their progress in a Live Activity.
- Resizing the window, or opening and closing iPhone Duo, keeps the folder, app or page you were on, and changes to a TV that you haven't saved.
- Choosing another TV no longer closes the terminals open on the previous one.
- Terminal has a smaller title and no light bands at its sides, and shows Hide Keyboard only while the keyboard is open.
- In light mode, the accent colors other than LG Red are darker so that text in them, and on them, is easier to read. Buttons in a light color, such as the accent colors in dark mode, have black labels.
- Lists and forms no longer stretch across a wide window.
- The app opens without waiting on the logo.
- After you close the app from the app switcher, it starts from Apps. If you only leave it, it comes back to the screen you were on.
- Cancel, Save and Done are symbols, as in the system's apps. Upload no longer uses the Share symbol, About has its own, and the icons of buttons that delete something are red. Clear Cache is dimmed when there's nothing to clear.
- On iPad, messages that mention the device say iPad instead of iPhone.
- The project's tests also check the Russian strings, and the ones that change with a number or the device.

### Fixed
- On iPad, choosing another screen in the sidebar while editing a TV no longer leaves the TV's settings on screen.
- In a narrow window, Terminal's last lines are no longer hidden behind the tab bar.
- In Apps, an installed app without a title shows its ID instead of an empty name.
- In Apps, installed apps no longer show a placeholder instead of their icon when many icons load at once.
- Info no longer leaves out details, such as the storage, or shows Homebrew Channel as not installed when the TV leaves a request unanswered. The app asks again, and if there's still no answer, the status is Unavailable.

## 1.5.3

### Changed
- Install IPK also accepts packages that were renamed when they were saved, such as app.ipk.zip, by recognizing their content.

### Fixed
- In Apps, choosing a file with Install IPK no longer does nothing: the installation starts, or a message says why the file can't be used.
- Install IPK copies the package before sending it to the TV, so the installation no longer depends on the original file staying available.

## 1.5.2

### Changed
- In landscape, the passcode screen shows the keypad beside the message, so every key and Forgot Passcode? fit without being cut off.
- On iPhone Duo partially folded, the passcode screen stays off the fold: on the right half when you hold it like a book, and with the message on the top half and the keypad on the bottom half when it stands like a laptop.
- With Touch ID or Face ID on, its button on the lock screen is beside Forgot Passcode? where there's room, so both fit on iPhone Duo.
- In Add TV, swiping the sheet down no longer discards what you typed. Use Back or Cancel to leave without saving.

### Fixed
- The tab bar no longer disappears until you reopen the app. It happened with a terminal open in Terminal, when returning to the app in landscape and unlocking it with the passcode.
- In Terminal, Delete now corrects what you're typing on TVs that only offer a basic terminal.
- Errors say what went wrong, such as a repository that can't be reached or a folder on the TV that can't be written to, instead of saying that the TV closed the connection during sign-in.
- Clear Log shows a message when the TV refuses to clear the log, instead of doing nothing.
- In Info, the remaining Developer Mode time no longer starts over each time the screen is redrawn.
- Corrected a grammatical error in the Italian description of Failsafe Mode.

## 1.5.1

### Changed
- Terminal uses SwiftTerm 1.99.6, the preview of SwiftTerm 2.0, which processes output faster and renders the terminal with Metal.
- While the keyboard is open in Terminal, the tab bar is hidden instead of showing through the keyboard, or on iPhone Duo's outer display, peeking out beside it. Hide Keyboard brings it back.
- Updated the libraries the SSH connection is built on, swift-nio 2.106.1 and swift-nio-ssh 0.3.8 among them.

### Fixed
- In Check Connection, the status of each service stays on the right of its row. Before, it moved under the name of SSH Developer Mode (9922) when the name didn't fit beside it.
- The Port field only accepts digits, also when typing on a hardware keyboard or pasting.

## 1.5.0

### Added
- **Italian**: the whole app is available in Italian, including error messages, Developer Mode setup and the permission prompts. It follows the language set on the iPhone, or the one chosen for Dev Manager in Settings › Apps. App names and descriptions from repositories, and messages from the TV, stay as their source provides them.
- A Delete Certificate button at the bottom of a certificate's page. As when swiping it in the list, a certificate that a TV signs in with can't be deleted until that TV uses another sign-in method.
- Terminal shows the open sessions in a bar at the top, so you can see which one is in use and how many are open, and switch between them with a tap. A dot shows whether each one is connecting, connected or disconnected.

### Changed
- Confirmations such as Uninstall, Remove, Delete, Replace and Clear Log appear as an alert in the center of the screen instead of a bubble that, on wider screens, didn't line up with the button you tapped.
- Confirmations show the name of the TV, certificate or file in the title, where a long name wraps, and keep the button short.
- On iPhone Duo partially folded, confirmations, the certificate messages and the progress panel of an operation appear on the right half when you hold it like a book, and on the top half when it stands like a laptop.
- A terminal session closes by itself when its shell ends, such as after `exit`, instead of showing "Session ended" with Reconnect, and the next open session takes its place. When the connection fails, the error and Reconnect still appear.
- The message shown when deleting a certificate that a TV signs in with explains that the TV couldn't connect without it.
- The project's tests check that every Italian string keeps the placeholders of its English text, so a translation can't show wrong values.

### Fixed
- With a passcode on, the biometry setting and the lock screen name the device's own biometry, such as Touch ID on iPhone Duo, instead of "Face ID or Touch ID", also when it isn't set up yet.
- In the sidebar on iPhone Duo's inner display, choosing another section now works after opening a page inside a section, such as an app's page, Root Settings or a crash report.
- Canceling a removal started by swiping a row no longer hides the row until the list reloads.

## 1.4.2

### Added
- In Apps › Available, each repository has a header: tap its name to hide or show its apps, so you can reach the next repository without scrolling past every app. Your choice is remembered.

### Changed
- Apps › Homebrew is now called Available.
- The Prepare a Developer Account step of the Developer Mode setup links to LG's Developer Mode guide, where you sign in or create your account.
- Checking off a step of the Developer Mode setup folds its instructions away, as in Dev Manager for desktop.
- Files shows Upload, New Folder, Select and Go To as separate buttons instead of one menu, and those that don't fit go to the system's overflow menu.
- In landscape on iPhone Duo's outer display, Manage TVs, Certificates, Settings and About are listed directly in the overflow menu instead of in a submenu.
- Terminal has a large title like the other tabs, and its text keeps a margin from the edges of the display.

### Fixed
- On iPhone Duo partially folded, the progress panel of an operation moves off the fold, as system alerts do: to the right half when you hold it like a book, and to the bottom half when it stands like a laptop.

## 1.4.1

### Changed
- Release notes on GitHub now include the changes of the version, taken from this changelog.

### Fixed
- Update checks keep the apps found on a repository's earlier pages when one of its later pages can't be loaded, instead of leaving out the whole repository.
- Update checks load linked manifests only for the apps installed on the TV, so large repositories no longer slow them down with requests for every app.

## 1.4

### Added
- **Repositories**: browse apps from the Non-Free Software repository and from your own repositories, next to the official webOS Homebrew catalog. Turn each one on or off from the new Repositories screen in Apps › Homebrew.
- **Add to TV**: offer a custom repository to Homebrew Channel, which opens on the TV with the address filled in for you to confirm with the remote.
- **Root Settings**: on TVs rooted with Homebrew Channel, turn Telnet, SSH Server, Block System Updates and Failsafe Mode on or off, and restart the TV to apply the changes (Info › Homebrew Channel).

### Changed
- Updates for installed apps are looked up in every repository you turned on.
- App icons are saved on the iPhone, so lists show them at once and offline. Settings › Clear Cache now removes icons and descriptions.
- The catalog reads repositories that publish all their apps on one page or that link their pages with `nextUrl`.
- Apps from repositories that link their manifest with `manifestUrl` can be installed and updated, and relative manifest and IPK addresses are supported.
- The project no longer sets a signing team, so local builds use your own.

### Fixed
- Restart TV reports connection and sign-in errors instead of showing the restart as done.
- A repository whose pages link back to each other no longer loads forever: browsing stops at a page already loaded, or after 50 pages.
- Pulling to refresh while a page is loading no longer mixes that page into the new list.

## 1.3

- First public release.
