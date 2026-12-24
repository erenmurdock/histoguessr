/// Outside the web build there is no DOM: nothing to listen to.
void Function() listenDomPointerDown(void Function() onDown) => () {};
