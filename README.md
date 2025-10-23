# orion-test-dev-project


This project is built using Swift, with zero Storyboard, using UI elements programmatically using UIKit classes.

Docs generated with Jazzy. You can run `open docs/index.html` in the terminal to display the docs in the browser.

Swiftlint added in build phases.


https://user-images.githubusercontent.com/29093946/228093990-c50815b2-0d1b-49ed-8999-bbb2c709789c.mov


# Description

The app does the following:

- Opens a web view in a specified URL, using a Firefox desktop user agent, where the browser pretends is loading the website in a Firefox desktop
- Does a JavaScript injection to change the text in the button in the above URL
- When clicking on the above button, it downloads the topSites extension and ''installs'' (mock implementation) in the Firefox extension folder
- When clicking on the button, it displays a list of 10 URL's - this is a mock implementation, not the real API from topSites API


<img width="486" alt="Captura de ecrã 2023-03-28, às 01 10 37" src="https://user-images.githubusercontent.com/29093946/228094133-255bf398-79f3-4217-8e96-ac86c8bb4c6a.png">



# Usage
The BrowserViewController class can be part of a larger iOS application. Depending on the application's requirements, it can be instantiated and presented modally or pushed onto a navigation stack. Once presented, the user can use the browser to navigate the web.
</details>


