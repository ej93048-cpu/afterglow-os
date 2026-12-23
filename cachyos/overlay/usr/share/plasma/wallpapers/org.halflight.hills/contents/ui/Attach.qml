// Puts SignIn on each page KDE's lock or sign-in screen shows.
import QtQuick

Item {
    id: attach
    property Item stack: null
    property Item footer: null
    property bool locked: false
    readonly property Item page: stack ? stack.currentItem : null
    property var done: []

    // At sign-in only the footer is known; the pages are next to it.
    onFooterChanged: {
        if (!stack && footer && footer.parent)
            stack = Array.from(footer.parent.children).find(c => c.initialItem !== undefined && c.currentItem !== undefined) || null;
    }
    onPageChanged: Qt.callLater(dress)
    function dress() {
        if (!page || done.includes(page) || !page.userList || page.actionItems === undefined) return;
        done = done.concat([page]);
        signIn.createObject(page, { page: page, footer: footer, locked: locked });
    }
    Component { id: signIn; SignIn {} }
}
