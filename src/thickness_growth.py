"""Controls that appear pop in flat and spring up to their full thickness; controls that go are simply gone."""

from PySide6.QtWidgets import QStackedWidget

from snap_scroll import SpringScroll

POP_FREQUENCY = 16.0
POP_DAMPING = .6
SMALL_ROW_HEIGHT = 160
SMALL_ROW_CONTROLS = 3


def pop_spring(parent, damping=POP_DAMPING):
	return SpringScroll(parent, frequency=POP_FREQUENCY, damping=damping, settle_distance=.004, settle_speed=.05)


def remember_layout_hide(widget):
	"""Mark a control the layout hides, or the small row holding it, so it springs up when it shows again."""
	window = widget.window()
	if widget is window or not window.isVisible():
		return
	hidden = widget
	while hidden is not None and hidden is not window and not hidden.isHidden():
		hidden = hidden.parentWidget()
	if hidden is None or hidden is window:
		return
	parent = hidden.parentWidget()
	if parent is None or not parent.isVisible() or isinstance(parent, QStackedWidget):
		return
	if hidden is not widget and hidden.height() > max(SMALL_ROW_HEIGHT, SMALL_ROW_CONTROLS * widget.height()):
		return
	if not getattr(hidden, 'own_appear_animation', False):
		hidden._hidden_by_layout = True


def grow_on_show(widget):
	window = widget.window()
	shown = widget
	while shown is not None and shown is not window and not getattr(shown, '_hidden_by_layout', False):
		shown = shown.parentWidget()
	if shown is None or shown is window or not window.isVisible():
		return
	shown._hidden_by_layout = False
	grow_widget(shown)


def grow_widget(widget):
	try:
		if not widget.isVisible():
			return
	except RuntimeError:
		return
	spring = getattr(widget, '_thickness_spring', None)
	if spring is None:
		spring = pop_spring(widget)
		spring.moved.connect(lambda: show_thickness(widget, spring))
		widget._thickness_spring = spring
	spring.jump(0)
	spring.glide(1)


def show_thickness(widget, spring):
	settled = not spring.moving and spring.value >= 1
	widget.setProperty('thicknessGrowth', None if settled else max(0.0, spring.value))
	widget.update()


def show_with_grow(widget):
	if not widget.isHidden():
		return
	widget.show()
	if widget.window().isVisible():
		grow_widget(widget)
