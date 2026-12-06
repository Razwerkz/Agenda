import QtQuick

// Monotonic session token. A request captures the current epoch and its
// callback is ignored once sign-in/sign-out has moved the session on.
QtObject {
    id: root

    property int epoch: 0

    function begin() {
        root.epoch += 1
        return root.epoch
    }

    function isCurrent(token) {
        return token === root.epoch
    }
}
