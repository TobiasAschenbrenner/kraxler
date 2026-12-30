import SwiftUI

struct TopoStripLayout {
    let frames: [CGRect]
    let offsets: [CGFloat]
    let contentWidth: CGFloat

    static func aspectRatio(for photos: [TopoPhoto]) -> CGFloat {
        guard let widest = photos.map(\.aspectRatio).max() else { return 4.0 / 3 }
        // Keep the entire widest image in view with a glimpse of its neighbor.
        return photos.count == 1 ? widest : max(1.05, widest / 0.84)
    }

    init(photos: [TopoPhoto], size: CGSize) {
        let widths = photos.map { $0.aspectRatio * size.height }
        let gap: CGFloat = 10
        func margin(_ width: CGFloat) -> CGFloat {
            guard photos.count > 1 else { return 0 }
            let inset = (size.width - width) / 2 - min(size.width * 0.1, width / 4)
            return max(KraxlerDesign.pagePadding, inset)
        }

        var x = margin(widths.first ?? 0)
        let rects = widths.map { width in
            defer { x += width + gap }
            return CGRect(x: x, y: 0, width: width, height: size.height)
        }
        let end = (rects.last?.maxX ?? 0) + margin(widths.last ?? 0)
        frames = rects
        contentWidth = max(size.width, end)
        offsets = rects.map { min(max(0, $0.midX - size.width / 2), max(0, end - size.width)) }
    }

    func nearest(to offset: CGFloat) -> Int {
        offsets.indices.min { abs(offsets[$0] - offset) < abs(offsets[$1] - offset) } ?? 0
    }
}

struct TopoStrip: UIViewControllerRepresentable {
    let gallery: TopoGallery

    func makeUIViewController(context: Context) -> TopoStripController {
        gallery.prepare()
        return TopoStripController(gallery: gallery)
    }

    func updateUIViewController(_ controller: TopoStripController, context: Context) {}
}

private final class PhotoScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

final class TopoStripController: UIViewController, UIScrollViewDelegate {
    private let gallery: TopoGallery
    private let strip = PhotoScrollView()
    private var buttons: [UIButton] = []
    private var layout: TopoStripLayout?
    private var lastSize = CGSize.zero
    private var dragStart = 0
    private var viewingPhoto = false

    init(gallery: TopoGallery) {
        self.gallery = gallery
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = strip
        strip.delegate = self
        strip.decelerationRate = .fast
        strip.contentInsetAdjustmentBehavior = .never
        strip.showsHorizontalScrollIndicator = false
        strip.isScrollEnabled = gallery.photos.count > 1
        strip.accessibilityIdentifier = "route-topo-gallery"
        for (index, photo) in gallery.photos.enumerated() {
            let button = UIButton(type: .custom)
            button.layer.cornerRadius = KraxlerDesign.compactRadius
            button.layer.cornerCurve = .continuous
            button.clipsToBounds = true
            button.imageView?.contentMode = .scaleAspectFit
            button.setTitleColor(.secondaryLabel, for: .normal)
            button.contentHorizontalAlignment = .fill
            button.contentVerticalAlignment = .fill
            button.accessibilityIdentifier = "open-topo-\(photo.topo.id)"
            button.addAction(UIAction { [weak self] _ in self?.open(index) }, for: .touchUpInside)
            strip.addSubview(button)
            buttons.append(button)
        }
    }

    override func updateProperties() {
        super.updateProperties()
        renderPhotos()
    }

    private func renderPhotos() {
        let current = gallery.index
        for (index, button) in buttons.enumerated() {
            let item = gallery.photos[index]
            let image = gallery.images[index]
            let failed = gallery.failures.contains(index)
            button.contentHorizontalAlignment = failed ? .center : .fill
            button.setTitle(failed ? "Retry" : nil, for: .normal)
            button.backgroundColor = image == nil ? .quaternarySystemFill : .clear
            button.tintColor = .secondaryLabel
            button.setImage(image, for: .normal)
            // Touch-down precedes recognition of both card drags and photo swipes.
            button.setImage(image, for: .highlighted)
            button.setImage(image, for: [.selected, .highlighted])
            button.isEnabled = image != nil || failed
            button.isSelected = index == current && buttons.count > 1
            button.accessibilityLabel = image != nil ? item.topo.imageDescription : (failed ? "Topo unavailable" : "Loading topo")
            button.accessibilityValue = image != nil && item.localURL != nil ? "Available offline" : nil
            let action = failed ? "Retry loading this photo" : "Opens full screen for zooming"
            button.accessibilityHint = buttons.count > 1 ? "Photo \(index + 1) of \(buttons.count). \(action)" : action
        }
        positionStrip()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = strip.bounds.size
        guard size != lastSize, size.width > 0, size.height > 0 else { return }
        lastSize = size
        let geometry = TopoStripLayout(photos: gallery.photos, size: size)
        layout = geometry
        strip.contentSize = CGSize(width: geometry.contentWidth, height: size.height)
        for (button, frame) in zip(buttons, geometry.frames) {
            button.bounds.size = frame.size
            button.center = CGPoint(x: frame.midX, y: frame.midY)
        }
        positionStrip()
    }

    private func positionStrip() {
        guard let layout, !strip.isDragging, !strip.isDecelerating else { return }
        strip.contentOffset.x = layout.offsets[gallery.index]
        emphasizeCurrentPhoto()
    }

    private func emphasizeCurrentPhoto() {
        guard let layout else { return }
        let x = strip.contentOffset.x
        for (index, button) in buttons.enumerated() {
            let center = layout.offsets[index]
            let neighbor = x < center ? index - 1 : index + 1
            let distance = layout.offsets.indices.contains(neighbor)
                ? abs(layout.offsets[neighbor] - center) : strip.bounds.width
            let fraction = min(1, abs(x - center) / max(distance, 1))
            button.alpha = viewingPhoto && gallery.index == index ? 0 : 1 - 0.32 * fraction
            let scale = UIAccessibility.isReduceMotionEnabled ? 1 : 1 - 0.06 * fraction
            button.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { emphasizeCurrentPhoto() }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        dragStart = layout?.nearest(to: strip.contentOffset.x) ?? gallery.index
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView, withVelocity velocity: CGPoint,
        targetContentOffset target: UnsafeMutablePointer<CGPoint>
    ) {
        guard let layout else { return }
        let proposed = abs(velocity.x) > 0.2
            ? dragStart + (velocity.x > 0 ? 1 : -1)
            : layout.nearest(to: target.pointee.x)
        let page = min(buttons.count - 1, max(0, proposed))
        target.pointee.x = layout.offsets[page]
        gallery.select(page)
    }

    private func open(_ index: Int) {
        if gallery.failures.contains(index) {
            gallery.prepare()
            return
        }
        guard gallery.images[index] != nil, presentedViewController == nil else { return }
        // UIKit hides its zoom source until dismissal. Keep it separate from
        // the buttons so paging can reveal the previous thumbnail immediately.
        let button = buttons[index]
        let source = UIImageView(image: gallery.images[index])
        source.frame = button.frame
        source.contentMode = .scaleAspectFit
        source.layer.cornerRadius = button.layer.cornerRadius
        source.layer.cornerCurve = .continuous
        source.clipsToBounds = true
        source.alpha = button.alpha
        strip.insertSubview(source, belowSubview: button)

        let viewer = TopoViewer(gallery: gallery, initialIndex: index)
        viewer.preferredTransition = .zoom(options: viewer.zoomOptions) { [weak self, weak viewer] _ in
            guard let self, let viewer else { return nil }
            if self.gallery.index == viewer.currentIndex { self.renderPhotos() }
            source.frame = self.buttons[viewer.currentIndex].frame
            source.image = self.gallery.images[viewer.currentIndex]
            return source
        }
        viewer.onClose = { [weak self] in
            source.removeFromSuperview()
            self?.viewingPhoto = false
            self?.emphasizeCurrentPhoto()
        }
        present(viewer, animated: true) { [weak self] in
            self?.viewingPhoto = true
            self?.emphasizeCurrentPhoto()
        }
        viewer.transitionCoordinator?.animate(alongsideTransition: { _ in
            button.alpha = 0
        })
    }
}
