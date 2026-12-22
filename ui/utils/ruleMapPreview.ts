import { mercator } from './polygonPath';
import type { PolygonWithHoles } from './wktParser';

export function getRulePreviewViewport(
  polygons: PolygonWithHoles[],
  width: number,
  height: number,
): { center: [number, number]; zoom: number } | null {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;

  for (const polygon of polygons) {
    for (const [lat, lng] of polygon.outer) {
      if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
      const [x, y] = mercator(lat, lng);
      minX = Math.min(minX, x);
      maxX = Math.max(maxX, x);
      minY = Math.min(minY, y);
      maxY = Math.max(maxY, y);
    }
  }

  if (!Number.isFinite(minX) || !Number.isFinite(minY) || width <= 0 || height <= 0) {
    return null;
  }

  // Show the whole world for dateline-crossing or world-spanning polygons.
  if (minX < 0 || maxX > 1 || maxX - minX > 0.5) {
    return { center: [0, 0], zoom: 0 };
  }

  const centerY = (minY + maxY) / 2;
  const lat = Math.atan(Math.sinh(Math.PI * (1 - 2 * centerY))) * 180 / Math.PI;
  const lng = (minX + maxX) * 180 - 180;
  const horizontalZoom = Math.log2(Math.max(width - 48, 1) / (256 * (maxX - minX)));
  const verticalZoom = Math.log2(Math.max(height - 48, 1) / (256 * (maxY - minY)));

  return {
    center: [lat, lng],
    zoom: Math.max(0, Math.min(12, horizontalZoom, verticalZoom)),
  };
}
