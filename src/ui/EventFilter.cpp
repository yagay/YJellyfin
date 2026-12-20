//
// Created by Tobias Hieta on 07/03/16.
//

#include "EventFilter.h"
#include "settings/SettingsComponent.h"
#include "input/InputKeyboard.h"
#include "player/PlayerComponent.h"
#include <QMouseEvent>
#include <QTouchEvent>
#include <QtMath>
#include <QtGlobal>
#include <QSettings>
#include <QDateTime>
#include <QVariant>
#include <QDebug>
#include <QQuickWindow>
#include <QQuickItem>

#include <QKeyEvent>
#include <QWheelEvent>
#include <QObject>

static QStringList desktopWhiteListedKeys = { "Media Play",
                                              "Media Pause",
                                              "Media Stop",
                                              "Media Next",
                                              "Media Previous",
                                              "Media Rewind",
                                              "Media FastForward",
                                              "Back"};

// These just happen to be mostly the same.
static QStringList win32BlackListedKeys = { "Media Play",
                                                      "Media Pause",
                                                      "Media Stop",
                                                      "Media Next",
                                                      "Media Previous",
                                                      "Media Rewind",
                                                      "Media FastForward"};

///////////////////////////////////////////////////////////////////////////////////////////////////
static QString keyEventToKeyString(QKeyEvent *kevent)
{
  // We ignore the KeypadModifier here since it's practically useless
  QKeySequence modifiers(kevent->modifiers() &= ~Qt::KeypadModifier);

  QKeySequence keySeq(kevent->key());
  QString key = keySeq.toString();

  // Qt tends to make up something weird for keys which don't cleanly map to text.
  // See e.g. QKeySequencePrivate::keyName() in the Qt sources.
  // We can't really know for sure which names are "good" or "bad", so we simply
  // allow printable latin1 characters, and mangle everything else.
  if ((key.size() > 0 && (key[0].unicode() < 32 || key[0].unicode() > 255)))
  {
    if (kevent->nativeVirtualKey() != 0)
    {
      key = "0x" + QString::number(kevent->nativeVirtualKey(), 16) + "V";
    }
    else
    {
      QString properKey;
      for (int n = 0; n < key.size(); n++)
        properKey += QString(n > 0 ? "+" : "") + "0x" + QString::number(key[n].unicode(), 16) + "Q";
      key = properKey;
    }
  }

  return modifiers.toString() + key;
}

///////////////////////////////////////////////////////////////////////////////////////////////////
bool EventFilter::eventFilter(QObject* watched, QEvent* event)
{
  QQuickWindow* window = qobject_cast<QQuickWindow*>(parent());


  // YJellyfin settings remain independent of upstream Jellyfin preferences.
  QSettings gestureSettings("YJellyfin", "PlayerGestures");
  if (window && !window->property("yjSettingsReady").toBool()) {
    window->setProperty("yjSettingsReady", true);
    for (const char* name : {"enabled", "feedback", "mouseDrag", "touchSwipe", "brightness", "centerPause"})
      window->setProperty(QByteArray("yj_") + name,
                          gestureSettings.value(name, QByteArray(name) == "mouseDrag" ? false : true));
    window->setProperty("yj_seekSeconds", gestureSettings.value("seekSeconds", 10));
    window->setProperty("yj_swipeSeconds", gestureSettings.value("swipeSeconds", 90));
    window->setProperty("yj_hudMs", gestureSettings.value("hudMs", 850));
  }
  if (window && event->type() == QEvent::DynamicPropertyChange) {
    auto* change = static_cast<QDynamicPropertyChangeEvent*>(event);
    const QByteArray key = change->propertyName();
    if (key.startsWith("yj_") && key != "yjSettingsReady") {
      const QByteArray setting = key.mid(3);
      gestureSettings.setValue(QString::fromUtf8(setting), window->property(key.constData()));
      qInfo() << "YJellyfin gesture setting updated:" << setting;
    }
  }
  const bool enabled = gestureSettings.value("enabled", true).toBool();
  const int stepMs = qBound(1, gestureSettings.value("seekSeconds", 10).toInt(), 120) * 1000;
  auto feedback = [window, &gestureSettings](const QString& message) {
    qInfo().noquote() << "YJellyfin gesture:" << message;
    if (window && gestureSettings.value("feedback", true).toBool())
      window->setProperty("gestureFeedback", message);
  };
  if (event->type() == QEvent::KeyPress) {
    auto* key = static_cast<QKeyEvent*>(event);
    if (!key->isAutoRepeat() && (key->modifiers() & (Qt::ControlModifier | Qt::AltModifier)) ==
        (Qt::ControlModifier | Qt::AltModifier)) {
      if (key->key() == Qt::Key_Q) {
        if (window) window->setProperty("yjQualityOpen", true);
        return true;
      }
      if (key->key() == Qt::Key_S) {
        if (window) window->setProperty("yjSettingsOpen", true);
        return true;
      }
      if (key->key() == Qt::Key_G) {
        gestureSettings.setValue("enabled", !enabled);
        if (window) window->setProperty("yj_enabled", !enabled);
        feedback(!enabled ? QStringLiteral("手势已启用") : QStringLiteral("手势已关闭"));
        return true;
      }
      if (key->key() == Qt::Key_Up || key->key() == Qt::Key_Down) {
        const int seconds = qBound(1, stepMs / 1000 + (key->key() == Qt::Key_Up ? 5 : -5), 120);
        gestureSettings.setValue("seekSeconds", seconds);
        if (window) window->setProperty("yj_seekSeconds", seconds);
        feedback(QStringLiteral("双击跳转 %1 秒").arg(seconds));
        return true;
      }
    }
  }
  if (enabled && window && window->width() > 0 && window->height() > 0 &&
      PlayerComponent::Get().isVideoWindowVisible()) {
    auto& player = PlayerComponent::Get();
    auto applySwipe = [&](const QPointF& origin, const QPointF& delta) -> bool {
      const qreal minTravel = qMax(45.0, window->width() * 0.035);
      if (qAbs(delta.x()) > minTravel && qAbs(delta.x()) > qAbs(delta.y()) * 1.5) {
        const qint64 duration = player.getDuration();
        if (duration <= 0) return false;
        const qint64 change = qRound64(delta.x() / window->width() *
                                       qBound(10, gestureSettings.value("swipeSeconds", 90).toInt(), 600) * 1000.0);
        const qint64 current = player.getPosition();
        const qint64 target = qBound(qint64(0), current + change, duration);
        player.seekTo(target);
        feedback(QStringLiteral("进度 %1%2 秒 → %3 / %4")
                 .arg(change >= 0 ? "+" : "-").arg(qAbs(target - current) / 1000)
                 .arg(target / 1000).arg(duration / 1000));
        return true;
      }
      if (qAbs(delta.y()) > 45 && qAbs(delta.y()) > qAbs(delta.x()) * 1.5) {
        const int change = qRound(-delta.y() / window->height() * 100.0);
        if (origin.x() > window->width() * 0.5) {
          const int volume = qBound(0, player.volume() + change, 100);
          player.setVolume(volume);
          feedback(QStringLiteral("音量 %1%").arg(volume));
        } else if (gestureSettings.value("brightness", true).toBool()) {
          m_videoBrightness = qBound(-100, m_videoBrightness + change * 2, 100);
          player.userCommand(QStringLiteral("set brightness %1").arg(m_videoBrightness));
          feedback(QStringLiteral("画面亮度 %1").arg(m_videoBrightness));
        } else return false;
        return true;
      }
      return false;
    };
    if (event->type() == QEvent::MouseButtonDblClick) {
      auto* mouse = static_cast<QMouseEvent*>(event);
      if (mouse->button() == Qt::LeftButton && mouse->position().y() < window->height() * 0.80) {
        const qreal fraction = mouse->position().x() / window->width();
        if (fraction < 0.35 || fraction > 0.65) {
          const qint64 duration = player.getDuration();
          if (duration > 0) {
            const qint64 delta = fraction < 0.35 ? -stepMs : stepMs;
            const qint64 current = player.getPosition();
            const qint64 target = qBound(qint64(0), current + delta, duration);
            player.seekTo(target);
            feedback(QStringLiteral("%1%2 秒").arg(delta > 0 ? "+" : "-").arg(qAbs(target-current) / 1000));
            return true;
          }
        } else if (gestureSettings.value("centerPause", true).toBool()) {
          return QObject::eventFilter(watched, event);
        }
      }
    }
    // Alt + left drag avoids hijacking native timeline/selection.
    if (gestureSettings.value("mouseDrag", false).toBool()) {
      if (event->type() == QEvent::MouseButtonPress) {
        auto* mouse = static_cast<QMouseEvent*>(event);
        m_mouseGestureArmed = mouse->button() == Qt::LeftButton &&
            (mouse->modifiers() & Qt::AltModifier) &&
            mouse->position().y() < window->height() * 0.80;
        if (m_mouseGestureArmed) { m_mouseStart = mouse->position(); return true; }
      } else if (event->type() == QEvent::MouseMove && m_mouseGestureArmed) {
        return true;
      } else if (event->type() == QEvent::MouseButtonRelease && m_mouseGestureArmed) {
        auto* mouse = static_cast<QMouseEvent*>(event);
        m_mouseGestureArmed = false;
        if (mouse->button() == Qt::LeftButton) {
          applySwipe(m_mouseStart, mouse->position() - m_mouseStart);
          return true;
        }
      }
    }
    if (gestureSettings.value("touchSwipe", true).toBool() &&
        (event->type() == QEvent::TouchBegin || event->type() == QEvent::TouchEnd ||
         event->type() == QEvent::TouchCancel)) {
      auto* touch = static_cast<QTouchEvent*>(event);
      if (event->type() == QEvent::TouchCancel) m_touchGestureArmed = false;
      else if (event->type() == QEvent::TouchBegin) {
        m_touchGestureArmed = touch->points().size() == 1 &&
            touch->points().first().position().y() < window->height() * 0.80;
        if (m_touchGestureArmed) m_touchStart = touch->points().first().position();
      } else {
        const bool armed = m_touchGestureArmed;
        m_touchGestureArmed = false;
        if (armed && touch->points().size() == 1 &&
            applySwipe(m_touchStart, touch->points().first().position() - m_touchStart)) return true;
      }
    }
  } else {
    m_mouseGestureArmed = false;
    m_touchGestureArmed = false;
  }

  if (window && window->property("webDesktopMode").toBool())
  {
    // For desktop mode we don't want fullblown keyboard handling in
    // the host yet. We just want to handle some specific keyboard
    // events.
    //
    if (event->type() == QEvent::KeyPress || event->type() == QEvent::KeyRelease || event->type() == QEvent::ShortcutOverride)
    {
      QKeyEvent* key = dynamic_cast<QKeyEvent*>(event);

      if (key)
      {
        InputBase::InputkeyState keystatus;

        if (event->type() == QEvent::KeyPress)
          keystatus = InputBase::KeyDown;
        else
          keystatus = InputBase::KeyUp;

        QString seq = keyEventToKeyString(key);
#ifdef Q_OS_WIN32
        if (win32BlackListedKeys.contains(seq))
        {
          return true;
        }
#endif

        if (desktopWhiteListedKeys.contains(seq))
        {
          InputKeyboard::Get().keyPress(seq, keystatus);
          return true;
        }
      }
    }

    if (event->type() == QEvent::MouseButtonPress || event->type() == QEvent::MouseButtonRelease)
    {
      QMouseEvent* mouseEvent = dynamic_cast<QMouseEvent*>(event);

      if (mouseEvent && (mouseEvent->button() == Qt::BackButton || mouseEvent->button() == Qt::ForwardButton)) {
        // Only trigger navigation on release, but block both press and release
        // to prevent WebEngine from interpreting press-without-release as a long-press
        if (event->type() == QEvent::MouseButtonRelease)
        {
          QQuickItem* webView = window->findChild<QQuickItem*>("web");

          if (mouseEvent->button() == Qt::BackButton)
            QMetaObject::invokeMethod(webView, "goBack");
          else
            QMetaObject::invokeMethod(webView, "goForward");
        }
        return true;
      }
    }

    // Block zoom keyboard shortcuts when zoom is disabled (but allow Ctrl+0 reset)
    bool allowZoom = SettingsComponent::Get().value(SETTINGS_SECTION_MAIN, "allowBrowserZoom").toBool();
    if (!allowZoom && (event->type() == QEvent::KeyPress || event->type() == QEvent::ShortcutOverride))
    {
      QKeyEvent* key = dynamic_cast<QKeyEvent*>(event);
      if (key && (key->modifiers() & Qt::ControlModifier))
      {
        if (key->key() == Qt::Key_Plus || key->key() == Qt::Key_Equal ||
            key->key() == Qt::Key_Minus)
          return true;
      }
    }

    // Block Ctrl+scroll zoom when zoom is disabled
    if (!allowZoom && event->type() == QEvent::Wheel)
    {
      QWheelEvent* wheel = dynamic_cast<QWheelEvent*>(event);
      if (wheel && (wheel->modifiers() & Qt::ControlModifier))
        return true;
    }

    return QObject::eventFilter(watched, event);
  }

  // ignore mouse events if mouse is disabled
  if  (SettingsComponent::Get().value(SETTINGS_SECTION_MAIN, "disablemouse").toBool() &&
       ((event->type() == QEvent::MouseMove) ||
        (event->type() == QEvent::MouseButtonPress) ||
        (event->type() == QEvent::MouseButtonRelease) ||
        (event->type() == QEvent::MouseButtonDblClick)))
  {
    return true;
  }

  if (event->type() == QEvent::KeyPress || event->type() == QEvent::KeyRelease)
  {
    // In konvergo we intercept all keyboard events and translate them
    // into web client actions. We need to do this so that we can remap
    // keyboard buttons to different events.
    //

    InputBase::InputkeyState keystatus;

    if (event->type() == QEvent::KeyPress)
      keystatus = InputBase::KeyDown;
    else
      keystatus = InputBase::KeyUp;

    QKeyEvent* kevent = dynamic_cast<QKeyEvent*>(event);
    if (!kevent)
      return QObject::eventFilter(watched, event);

    QString keyName = keyEventToKeyString(kevent);

#ifdef Q_OS_WIN32
    // On Windows, ignore media keys as they are handled elsewhere.
    if (win32BlackListedKeys.contains(keyName))
      return true;
#endif

    if (keystatus == InputBase::KeyDown)
    {
      // Swallow auto-repeated keys (isAutoRepeat doesn't always work - QTBUG-57335)
      // Do this only for non-modifier keys (QKeyEvent::text serves as a heuristic
      // to distinguish them from normal key presses)
      if (kevent->text().size())
      {
        if (m_currentKeyDown)
          return true;
        m_currentKeyDown = true;
      }
    }
    else
      m_currentKeyDown = false;

    if (kevent->spontaneous() && !kevent->isAutoRepeat())
    {
      InputKeyboard::Get().keyPress(keyName, keystatus);
      return true;
    }
  }
  else if (event->type() == QEvent::Wheel)
  {
    return true;
  }
  else if (event->type() == QEvent::MouseButtonPress)
  {
    // ignore right clicks that would show context menu
    QMouseEvent *mouseEvent = dynamic_cast<QMouseEvent*>(event);
    if ((mouseEvent) && (mouseEvent->button() == Qt::RightButton))
      return true;
  }
  else if (event->type() == QEvent::Drop)
  {
    // QtWebEngine would accept the drop and unload web-client.
    return true;
  }

  return QObject::eventFilter(watched, event);
}
