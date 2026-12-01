/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Paints a shelf only while its complete vertical extent is inside the
/// nearest scroll viewport.
///
/// TV shelves are navigated as indivisible units. Suppressing a shelf while it
/// crosses a viewport edge avoids the visually broken half-card fragments that
/// a conventional clipped scroll view produces between focus stops.
class FullyVisibleShelf extends SingleChildRenderObjectWidget {
  const FullyVisibleShelf({
    super.key,
    required super.child,
    this.allowBottomPeek = false,
  });

  final bool allowBottomPeek;

  @override
  RenderFullyVisibleShelf createRenderObject(BuildContext context) =>
      RenderFullyVisibleShelf(allowBottomPeek: allowBottomPeek);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFullyVisibleShelf renderObject,
  ) {
    renderObject.allowBottomPeek = allowBottomPeek;
  }
}

class RenderFullyVisibleShelf extends RenderProxyBox {
  RenderFullyVisibleShelf({required bool allowBottomPeek})
      : _allowBottomPeek = allowBottomPeek;

  bool _allowBottomPeek;

  bool get allowBottomPeek => _allowBottomPeek;

  set allowBottomPeek(bool value) {
    if (_allowBottomPeek == value) return;
    _allowBottomPeek = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  Rect? get _boundsInViewport {
    if (!attached || !hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport == null || viewport is! RenderBox) return null;
    final viewportBox = viewport as RenderBox;
    if (!viewportBox.hasSize) return null;
    return MatrixUtils.transformRect(
      getTransformTo(viewportBox),
      Offset.zero & size,
    );
  }

  bool get isFullyVisible {
    final shelfBounds = _boundsInViewport;
    if (shelfBounds == null) return true;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport == null || viewport is! RenderBox) return true;
    final viewportBox = viewport as RenderBox;
    final viewportBounds = Offset.zero & viewportBox.size;
    const tolerance = 0.5;
    return shelfBounds.top >= viewportBounds.top - tolerance &&
        shelfBounds.bottom <= viewportBounds.bottom + tolerance;
  }

  bool get isVisibleForPainting {
    if (isFullyVisible) return true;
    if (!allowBottomPeek) return false;
    final shelfBounds = _boundsInViewport;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (shelfBounds == null || viewport is! RenderBox) return true;
    final viewportBox = viewport as RenderBox;
    final viewportBounds = Offset.zero & viewportBox.size;
    const tolerance = 0.5;
    return shelfBounds.top >= viewportBounds.top - tolerance &&
        shelfBounds.top < viewportBounds.bottom - tolerance;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (isVisibleForPainting) super.paint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      isVisibleForPainting && super.hitTestChildren(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (isVisibleForPainting) super.visitChildrenForSemantics(visitor);
  }
}
