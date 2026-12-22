import { useEffect, useMemo, useRef, useState } from 'react';
import { Map, ZoomControl, type PigeonProps } from 'pigeon-maps';
import { parseWKTGeometry, type PolygonWithHoles } from '../utils/wktParser';
import { getRulePreviewViewport } from '../utils/ruleMapPreview';
import { MapPolygonLayer } from './MapPolygonLayer';

function RuleGeometryLayer({
  polygons, color, mapState, latLngToPixel,
}: PigeonProps & { polygons: PolygonWithHoles[]; color: string }) {
  if (!mapState || mapState.width <= 0 || mapState.height <= 0 || !latLngToPixel) return null;

  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden">
      <MapPolygonLayer
        polygons={polygons}
        color={color}
        mapState={mapState}
        latLngToPixel={latLngToPixel}
      />
    </div>
  );
}

interface RuleMapPreviewProps {
  geometry: string;
  color: string;
  height?: number;
}

export function RuleMapPreview({ geometry, color, height = 256 }: RuleMapPreviewProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(0);
  const polygons = useMemo(() => {
    const parsed = parseWKTGeometry(geometry);
    return parsed ? ('polygons' in parsed ? parsed.polygons : [parsed]) : [];
  }, [geometry]);
  const viewport = useMemo(
    () => getRulePreviewViewport(polygons, width, height),
    [polygons, width, height],
  );

  useEffect(() => {
    const container = containerRef.current;
    if (!container) return;
    const observer = new ResizeObserver(entries => setWidth(entries[0].contentRect.width));
    observer.observe(container);
    return () => observer.disconnect();
  }, [polygons.length]);

  if (polygons.length === 0) {
    return <p className="text-sm text-gray-600">Map preview unavailable: no valid polygon geometry.</p>;
  }

  return (
    <div ref={containerRef} style={{ height }} className="w-full overflow-hidden rounded-md border border-gray-200 bg-gray-50">
      {width > 0 && (viewport ? (
        <Map key={Math.round(width)} defaultCenter={viewport.center} defaultZoom={viewport.zoom} minZoom={0} maxZoom={18} metaWheelZoom>
          <RuleGeometryLayer polygons={polygons} color={color} />
          <ZoomControl />
        </Map>
      ) : (
        <p className="p-3 text-sm text-gray-600">Map preview unavailable: invalid polygon coordinates.</p>
      ))}
    </div>
  );
}
