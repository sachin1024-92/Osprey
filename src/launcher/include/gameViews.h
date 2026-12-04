// Changed in Osprey, a fork of KytyPS5, in December 2026. The git history lists each change.
#ifndef GAME_VIEWS_H
#define GAME_VIEWS_H

#include "gameContent.h"
#include "launcherTheme.h"

#include <algorithm>

#include <QAbstractItemView>
#include <QCache>
#include <QCoreApplication>
#include <QEvent>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QLinearGradient>
#include <QListView>
#include <QPaintEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPalette>
#include <QPixmap>
#include <QResizeEvent>
#include <QScrollBar>
#include <QStackedWidget>
#include <QString>
#include <QStyle>
#include <QStyledItemDelegate>
#include <QTreeWidget>
#include <QtConcurrent/QtConcurrentRun>

inline constexpr int GAME_NAME_COLUMN             = 0;
inline constexpr int GAME_SERIAL_COLUMN           = 1;
inline constexpr int GAME_VERSION_COLUMN          = 2;
inline constexpr int GAME_FIRMWARE_VERSION_COLUMN = 3;
inline constexpr int GAME_SIZE_COLUMN             = 4;
inline constexpr int GAME_PATH_COLUMN             = 5;
inline constexpr int GAME_STATUS_COLUMN           = 6;
inline constexpr int GAME_COMMENT_COLUMN          = 7;

// Holds the transparent list and grid views and paints the selected game's pic0 behind both.
// Osprey: pic0 is decoded on a worker thread and the last few are cached, so moving through the
// library never waits on disk; with the Osprey theme the views sit on a rounded panel, and an
// empty library shows how to add games.
class GameViews: public QStackedWidget {
public:
	using QStackedWidget::QStackedWidget;

	void SetBackgroundImage(const QString& key) {
		if (m_path == key) {
			return;
		}
		m_path = key;
		if (key.isEmpty()) {
			SetSource(QPixmap());
			return;
		}
		if (const auto* cached = m_cache.object(key); cached != nullptr) {
			SetSource(*cached);
			return;
		}
		const auto load = [key]() {
			QImage image;
			image.loadFromData(GameContent::ReadFile(key, QStringLiteral("sce_sys/pic0.png"),
			                                         GameContent::MaxImageSize));
			// Dimmed behind the cards, 1920 pixels across is all a background needs.
			if (image.width() > 1920) {
				image = image.scaledToWidth(1920, Qt::SmoothTransformation);
			}
			return image;
		};
		// Archives keep a shared decompression cache, so read them on this thread.
		if (GameContent::IsArchive(key)) {
			Store(key, load());
			return;
		}
		auto* watcher = new QFutureWatcher<QImage>(this);
		QObject::connect(watcher, &QFutureWatcher<QImage>::finished, this, [this, watcher, key]() {
			watcher->deleteLater();
			Store(key, watcher->result());
		});
		watcher->setFuture(QtConcurrent::run(load));
	}

	// Osprey: the search text while it hides every game, so the panel can say so; empty otherwise.
	void SetNoMatches(const QString& query) {
		if (m_no_matches != query) {
			m_no_matches = query;
			update();
		}
	}

	// Waits for a background that is still loading (tests).
	void WaitForBackground() {
		// QFutureWatcherBase carries the Q_OBJECT that findChildren needs.
		for (auto* watcher: findChildren<QFutureWatcherBase*>()) {
			watcher->waitForFinished();
		}
		QCoreApplication::sendPostedEvents();
		QCoreApplication::processEvents();
	}

protected:
	void resizeEvent(QResizeEvent* event) override {
		QStackedWidget::resizeEvent(event);
		UpdateScaledBackground();
	}

	void paintEvent(QPaintEvent* event) override {
		QPainter   painter(this);
		const bool osprey = LauncherTheme::IsOsprey();
		const auto app    = QGuiApplication::palette();
		auto       base   = app.color(QPalette::Base);
		const auto panel  = QRectF(rect()).adjusted(0.5, 0.5, -0.5, -0.5);
		if (osprey) {
			painter.setRenderHint(QPainter::Antialiasing);
			QPainterPath clip;
			clip.addRoundedRect(panel, PANEL_RADIUS, PANEL_RADIUS);
			painter.setClipPath(clip);
			painter.fillRect(rect(), QColor(0x0e141b));
		} else if (m_scaled.isNull()) {
			painter.fillRect(event->rect(), base);
		}
		if (!m_scaled.isNull()) {
			painter.drawPixmap((width() - m_scaled.width()) / 2, (height() - m_scaled.height()) / 2,
			                   m_scaled);
			if (osprey) {
				// Darker toward the bottom, where the cards' text sits.
				QLinearGradient fade(0, 0, 0, height());
				fade.setColorAt(0, QColor(11, 15, 20, 165));
				fade.setColorAt(1, QColor(11, 15, 20, 240));
				painter.fillRect(rect(), fade);
			} else {
				base.setAlpha(160);
				painter.fillRect(event->rect(), base);
			}
		}
		if (IsEmpty()) {
			PaintMessage(painter, app, QCoreApplication::translate("GameViews", "Your library is empty"),
			             QCoreApplication::translate("GameViews", "Add a game folder in Global settings. "
			                                                      "Osprey finds every game in it."));
		} else if (!m_no_matches.isEmpty()) {
			PaintMessage(painter, app,
			             QCoreApplication::translate("GameViews", "No games match \u201c%1\u201d")
			                 .arg(m_no_matches),
			             QCoreApplication::translate("GameViews", "Search by name or by serial, "
			                                                      "like PPSA01234."));
		}
		if (osprey) {
			painter.setClipping(false);
			painter.setPen(QPen(QColor(0x1c2633), 1));
			painter.setBrush(Qt::NoBrush);
			painter.drawRoundedRect(panel, PANEL_RADIUS, PANEL_RADIUS);
		}
	}

private:
	static constexpr qreal PANEL_RADIUS = 18;

	void Store(const QString& key, const QImage& image) {
		const auto pixmap = QPixmap::fromImage(image);
		m_cache.insert(key, new QPixmap(pixmap));
		if (m_path == key) {
			SetSource(pixmap);
		}
	}

	void SetSource(const QPixmap& source) {
		m_source = source;
		UpdateScaledBackground();
		update();
	}

	[[nodiscard]] bool IsEmpty() const {
		const auto* view = qobject_cast<const QAbstractItemView*>(currentWidget());
		return view != nullptr && view->model() != nullptr && view->model()->rowCount() == 0;
	}

	void PaintMessage(QPainter& painter, const QPalette& app, const QString& title,
	                  const QString& hint) const {
		const auto center = rect().center();
		painter.save();
		painter.setOpacity(0.35);
		const auto mark = QIcon(QStringLiteral(":/icons/osprey.svg")).pixmap(QSize(72, 72));
		painter.drawPixmap(center.x() - 36, center.y() - 96, mark);
		painter.setOpacity(1);
		auto font = this->font();
		font.setPointSizeF(font.pointSizeF() * 1.5);
		font.setBold(true);
		painter.setFont(font);
		painter.setPen(app.color(QPalette::Text));
		const QRect title_rect(16, center.y() - 12, width() - 32, 32);
		painter.drawText(title_rect, Qt::AlignCenter,
		                 painter.fontMetrics().elidedText(title, Qt::ElideMiddle, title_rect.width()));
		font.setPointSizeF(this->font().pointSizeF());
		font.setBold(false);
		painter.setFont(font);
		auto muted = app.color(QPalette::Text);
		muted.setAlpha(150);
		painter.setPen(muted);
		painter.drawText(QRect(16, center.y() + 24, width() - 32, 24), Qt::AlignCenter, hint);
		painter.restore();
	}

	void UpdateScaledBackground() {
		// Smooth scaling once per size: painting then only copies the cached pixmap.
		m_scaled = m_source.isNull() ? QPixmap()
		                             : m_source.scaled(size(), Qt::KeepAspectRatioByExpanding,
		                                               Qt::SmoothTransformation);
	}

	QString                  m_path;
	QString                  m_no_matches;
	QPixmap                  m_source;
	QPixmap                  m_scaled;
	QCache<QString, QPixmap> m_cache {8};
};

// Marks a title's cover with a pill in the top-right corner; stack_row stacks badges vertically.
inline void PaintBadge(QPainter* painter, const QRect& cover, QFont font, const QString& text,
                       const QColor& color, int stack_row) {
	font.setBold(true);
	const QFontMetrics metrics(font);
	const int          inset = metrics.height() / 3;
	const int          gap   = metrics.height() / 4;
	QRect              badge(0, 0, metrics.horizontalAdvance(text) + 2 * inset, metrics.height());
	badge.moveTopRight(cover.topRight() +
	                   QPoint(-inset, inset + stack_row * (metrics.height() + gap)));
	painter->save();
	painter->setRenderHint(QPainter::Antialiasing);
	painter->setPen(Qt::NoPen);
	painter->setBrush(color);
	painter->drawRoundedRect(badge, 4, 4);
	painter->setFont(font);
	painter->setPen(QColor(0xeeedfe));
	painter->drawText(badge, Qt::AlignCenter, text);
	painter->restore();
}

// A card on a translucent panel, so the text keeps its contrast over the game background.
// Osprey: rounded cards that lift on hover, a gradient ring and glow on the selected game, and
// covers clipped to rounded corners. Colours come from the palette, so every theme fits.
class GameGridDelegate: public QStyledItemDelegate {
public:
	using QStyledItemDelegate::QStyledItemDelegate;

	static constexpr int CARD_MARGIN  = 5;  // room for the shadow, glow and hover lift
	static constexpr int CARD_PADDING = 10; // cover inset inside the card
	static constexpr int CARD_RADIUS  = 14;
	static constexpr int COVER_RADIUS = 10;

	QSize sizeHint(const QStyleOptionViewItem& option,
	               const QModelIndex& /*index*/) const override {
		const int inset = CARD_MARGIN + CARD_PADDING;
		return option.decorationSize +
		       QSize(2 * inset, 2 * inset + 10 + 2 * option.fontMetrics.lineSpacing() + 4);
	}

	void paint(QPainter* painter, const QStyleOptionViewItem& option,
	           const QModelIndex& index) const override {
		// The stylesheet made the view's own palette transparent, so take colours from the app's.
		const auto app      = QGuiApplication::palette();
		const bool dark     = app.color(QPalette::Window).lightness() < 128;
		const bool hover    = option.state.testFlag(QStyle::State_MouseOver);
		const bool selected = option.state.testFlag(QStyle::State_Selected);
		const auto accent   = app.color(QPalette::Highlight);
		auto       accent_2 = app.color(QPalette::LinkVisited);
		if (accent_2 == accent || accent_2.saturation() < 60) {
			accent_2 = accent.darker(130);
		}

		painter->save();
		painter->setRenderHint(QPainter::Antialiasing);
		painter->setRenderHint(QPainter::SmoothPixmapTransform);

		QRectF card = QRectF(option.rect).adjusted(CARD_MARGIN, CARD_MARGIN, -CARD_MARGIN,
		                                           -CARD_MARGIN);
		if (hover && !selected) {
			card.translate(0, -2);
		}
		// A soft shadow, then the selection glow.
		painter->setPen(Qt::NoPen);
		for (int i = 0; i < 3; i++) {
			painter->setBrush(QColor(0, 0, 0, dark ? 34 - 11 * i : 14 - 4 * i));
			painter->drawRoundedRect(card.adjusted(-i, 3 - i, i, 5 + i), CARD_RADIUS + i,
			                         CARD_RADIUS + i);
		}
		if (selected) {
			auto glow = accent;
			painter->setBrush(Qt::NoBrush);
			for (int i = 0; i < 3; i++) {
				glow.setAlpha(70 - 26 * i);
				painter->setPen(QPen(glow, 2));
				const qreal grow = 1 + 2 * i;
				painter->drawRoundedRect(card.adjusted(-grow, -grow, grow, grow),
				                         CARD_RADIUS + grow, CARD_RADIUS + grow);
			}
		}

		auto panel = app.color(QPalette::Base);
		if (hover || selected) {
			panel = dark ? panel.lighter(135) : panel.darker(104);
		}
		panel.setAlpha(235);
		painter->setBrush(panel);
		if (selected) {
			QLinearGradient ring(card.topLeft(), card.bottomRight());
			ring.setColorAt(0, accent);
			ring.setColorAt(1, accent_2);
			painter->setPen(QPen(QBrush(ring), 2));
		} else {
			painter->setPen(QPen(app.color(hover ? QPalette::Midlight : QPalette::Mid), 1));
		}
		painter->drawRoundedRect(card, CARD_RADIUS, CARD_RADIUS);

		const QRectF cover(card.topLeft() + QPointF(CARD_PADDING, CARD_PADDING),
		                   QSizeF(option.decorationSize));
		painter->save();
		QPainterPath clip;
		clip.addRoundedRect(cover, COVER_RADIUS, COVER_RADIUS);
		painter->setClipPath(clip);
		const auto icon = index.data(Qt::DecorationRole).value<QIcon>();
		painter->drawPixmap(cover.toRect(),
		                    icon.pixmap(option.decorationSize, painter->device()->devicePixelRatioF()));
		if (hover) {
			painter->fillRect(cover, QColor(255, 255, 255, dark ? 18 : 28));
		}
		painter->restore();

		const auto cover_rect = cover.toRect();
		const bool pro        = index.data(Qt::UserRole).toBool();
		const bool vr         = index.data(Qt::UserRole + 1).toBool();
		if (pro) {
			PaintBadge(painter, cover_rect, option.font, QStringLiteral("PS5 PRO"), QColor(0x534ab7),
			           0);
		}
		if (vr) {
			PaintBadge(painter, cover_rect, option.font, QStringLiteral("VR"), QColor(0x2f80ed),
			           pro ? 1 : 0);
		}

		auto text_color = app.color(QPalette::Text);
		QRect line(cover_rect.left(), cover_rect.bottom() + 1 + 10, cover_rect.width(),
		           option.fontMetrics.lineSpacing());
		auto title_font = option.font;
		title_font.setBold(true);
		painter->setFont(title_font);
		painter->setPen(text_color);
		painter->drawText(line, Qt::AlignLeft | Qt::AlignVCenter,
		                  painter->fontMetrics().elidedText(index.data().toString(), Qt::ElideRight,
		                                                    line.width()));

		line.translate(0, line.height() + 2);
		const auto size    = index.siblingAtColumn(GAME_SIZE_COLUMN).data().toString();
		const auto details = index.siblingAtColumn(GAME_SERIAL_COLUMN).data().toString();
		text_color.setAlpha(150);
		painter->setFont(option.font);
		painter->setPen(text_color);
		painter->drawText(line, Qt::AlignRight | Qt::AlignVCenter, size);
		line.setRight(line.right() - option.fontMetrics.horizontalAdvance(size) - 8);
		painter->drawText(line, Qt::AlignLeft | Qt::AlignVCenter,
		                  option.fontMetrics.elidedText(details, Qt::ElideRight, line.width()));
		painter->restore();
	}
};

// The list's name cell, with the PS5 Pro and VR badges over its icon.
class GameListNameDelegate: public QStyledItemDelegate {
public:
	using QStyledItemDelegate::QStyledItemDelegate;

	void paint(QPainter* painter, const QStyleOptionViewItem& option,
	           const QModelIndex& index) const override {
		QStyledItemDelegate::paint(painter, option, index);
		const bool pro = index.data(Qt::UserRole).toBool();
		const bool vr  = index.data(Qt::UserRole + 1).toBool();
		if (!pro && !vr) {
			return;
		}
		QStyleOptionViewItem opt(option);
		initStyleOption(&opt, index);
		const auto icon = opt.widget->style()->subElementRect(QStyle::SE_ItemViewItemDecoration,
		                                                      &opt, opt.widget);
		// The list's small icon takes a smaller badge than the grid's covers.
		auto font = opt.font;
		font.setPixelSize(icon.height() / 5);
		if (pro) {
			PaintBadge(painter, icon, font, QStringLiteral("PRO"), QColor(0x534ab7), 0);
		}
		if (vr) {
			PaintBadge(painter, icon, font, QStringLiteral("VR"), QColor(0x2f80ed), pro ? 1 : 0);
		}
	}
};

// Shows the list's games as cards in the grid: both views share the items and the current game.
// The width QListView lays a left-to-right grid out in (QListViewPrivate::prepareItemsLayout): it
// always sets the scroll bar's width aside, unless the style draws the bar over the items.
inline int GameGridLayoutWidth(const QListView* grid) {
	int         width = grid->maximumViewportSize().width();
	const auto* bar   = grid->verticalScrollBar();
	auto*       style = grid->style();
	if (grid->verticalScrollBarPolicy() == Qt::ScrollBarAsNeeded &&
	    style->pixelMetric(QStyle::PM_ScrollView_ScrollBarOverlap, nullptr, bar) == 0) {
		int frame = 0;
		if (style->styleHint(QStyle::SH_ScrollView_FrameOnlyAroundContents, nullptr, grid) != 0) {
			frame = 2 * style->pixelMetric(QStyle::PM_DefaultFrameWidth, nullptr, grid);
		}
		width -= style->pixelMetric(QStyle::PM_ScrollBarExtent, nullptr, bar) + frame;
	}
	return width;
}

// Osprey: covers grow or shrink a little from the size chosen with the slider, so every row of
// cards fills the panel instead of leaving a gap on the right.
inline void FitGameGrid(QListView* grid) {
	const int target = grid->property("osprey_cover_size").toInt();
	if (target <= 0) {
		return;
	}
	const int inset   = GameGridDelegate::CARD_MARGIN + GameGridDelegate::CARD_PADDING;
	const int spacing = grid->spacing();
	// QListView starts a row at `spacing` and wraps an item that would end past width - 1.
	const int room    = GameGridLayoutWidth(grid) - 1 - spacing;
	const int cell    = target + 2 * inset + spacing;
	const int columns = std::max(1, (room + cell / 2) / cell);
	const int cover   = std::clamp(room / columns - spacing - 2 * inset, target * 3 / 4, target * 5 / 4);
	if (cover > 0 && grid->iconSize().width() != cover) {
		grid->setIconSize(QSize(cover, cover));
	}
}

class GameGridFitter: public QObject {
public:
	explicit GameGridFitter(QListView* grid): QObject(grid), m_grid(grid) {}

	bool eventFilter(QObject* /*watched*/, QEvent* event) override {
		if (event->type() == QEvent::Resize) {
			FitGameGrid(m_grid);
		}
		return false;
	}

private:
	QListView* m_grid;
};

inline void SetupGameGrid(QTreeWidget* list, QListView* grid) {
	grid->setModel(list->model());
	grid->setSelectionModel(list->selectionModel());
	grid->setViewMode(QListView::IconMode);
	grid->setMovement(QListView::Static);
	grid->setResizeMode(QListView::Adjust);
	grid->setSpacing(4);
	grid->setUniformItemSizes(true);
	grid->setItemDelegate(new GameGridDelegate(grid));
	grid->viewport()->installEventFilter(new GameGridFitter(grid));
	// Osprey: hover feedback on the cards, and smooth scrolling in both views.
	grid->setMouseTracking(true);
	grid->viewport()->setAttribute(Qt::WA_Hover, true);
	for (QAbstractItemView* view: {static_cast<QAbstractItemView*>(grid),
	                               static_cast<QAbstractItemView*>(list)}) {
		view->setVerticalScrollMode(QAbstractItemView::ScrollPerPixel);
		view->verticalScrollBar()->setSingleStep(24);
	}
	// A card also shows other columns (the size arrives late), which the grid does not repaint on.
	QObject::connect(list->model(), &QAbstractItemModel::dataChanged, grid->viewport(),
	                 qOverload<>(&QWidget::update));
}

#endif // GAME_VIEWS_H
