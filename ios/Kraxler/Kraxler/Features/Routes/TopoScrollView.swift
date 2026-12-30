import UIKit

final class TopoScrollView: UIScrollView, UIScrollViewDelegate {
    private let photo = UIImageView()
    private let status = UILabel()
    var onZoom: ((Bool) -> Void)?
    var isFitted: Bool { !isZooming && zoomScale <= minimumZoomScale + 0.001 }
    private var viewport: CGSize = .zero

    init(description: String) {
        super.init(frame: .zero)
        delegate = self
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        maximumZoomScale = 8
        photo.contentMode = .scaleAspectFit
        addSubview(photo)
        status.textColor = .secondaryLabel
        status.textAlignment = .center
        status.font = .preferredFont(forTextStyle: .body)
        status.text = "Loading topo"
        addSubview(status)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        isAccessibilityElement = true
        accessibilityIdentifier = "topo-viewer-image"
        accessibilityLabel = description
        accessibilityTraits = [.image, .adjustable]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func display(_ image: UIImage?, failed: Bool) {
        status.text = failed ? "Topo unavailable" : "Loading topo"
        status.isHidden = image != nil
        guard photo.image !== image else { return }
        photo.image = image
        viewport = .zero
        setNeedsLayout()
    }

    func photoRect(in container: UIView) -> CGRect? {
        guard photo.image != nil else { return nil }
        layoutIfNeeded()
        return photo.convert(photo.bounds, to: container)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !status.isHidden { status.frame = bounds }
        guard viewport != bounds.size, bounds.width > 0, bounds.height > 0,
              let size = photo.image?.size, size.width > 0, size.height > 0 else { return }
        viewport = bounds.size
        zoomScale = minimumZoomScale
        let fit = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = CGSize(width: size.width * fit, height: size.height * fit)
        photo.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerPhoto()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerPhoto()
        onZoom?(isFitted)
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        onZoom?(false)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        onZoom?(isFitted)
    }

    private func centerPhoto() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        photo.center = CGPoint(x: x + contentSize.width / 2, y: y + contentSize.height / 2)
        accessibilityValue = Double(zoomScale).formatted(.percent.precision(.fractionLength(0)))
    }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        guard photo.image != nil else { return }
        let animate = !UIAccessibility.isReduceMotionEnabled
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: animate)
        } else {
            let focus = tap.location(in: photo)
            let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
            zoom(to: CGRect(x: focus.x - size.width / 2, y: focus.y - size.height / 2,
                            width: size.width, height: size.height), animated: animate)
        }
    }

    override func accessibilityIncrement() {
        setZoomScale(min(zoomScale * 2, maximumZoomScale), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    override func accessibilityDecrement() {
        setZoomScale(max(zoomScale / 2, minimumZoomScale), animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
