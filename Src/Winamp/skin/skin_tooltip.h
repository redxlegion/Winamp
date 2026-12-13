/*
  The tips of the windows of the player.

  The client of windows shows the name of the thing that is under the
  mouse of the user, the same way this port shows it: the tip comes
  after the mouse has been still for a moment, and it goes away when the
  mouse is moved away from the thing.
*/

#ifndef NULLSOFT_WINAMP_SKIN_TOOLTIP_H
#define NULLSOFT_WINAMP_SKIN_TOOLTIP_H

#include <memory>

class SkinTooltip
{
public:
  SkinTooltip();
  ~SkinTooltip();

  /* the tip of the thing that is under the mouse of the user */
  void setText(const wchar_t *text, int x, int y);

  /* the tip is let go */
  void clear();

  /* the tips are shown or not */
  void setEnabled(bool enabled) { this->enabled = enabled; }
  bool isEnabled() const { return enabled; }

private:
  void show(int x, int y);
  void hide();

  std::unique_ptr<struct SkinTooltipImpl> impl;
  bool enabled;
};

/*
  The tip of the thing of the window of the player that is at the place
  of the mouse.  The names of them are the ones of the client of
  windows.
*/
const wchar_t *SkinTooltipForAction(int action, int x, int y);

#endif
