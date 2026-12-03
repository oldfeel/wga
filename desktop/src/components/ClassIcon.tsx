import { useEffect, useState } from "react";
import Box from "@mui/material/Box";
import { classIconFileId } from "../classIcons";
import { requestIcon } from "../icons";

export default function ClassIcon({
  className,
  size = 28,
}: {
  className?: string | null;
  size?: number;
}) {
  const fileId = classIconFileId(className);
  const [src, setSrc] = useState<string | null>(null);

  useEffect(() => {
    if (!fileId) {
      setSrc(null);
      return;
    }
    return requestIcon(fileId, setSrc);
  }, [fileId]);

  const initial = (className || "?").trim().slice(0, 1) || "?";

  return (
    <Box
      sx={{
        width: size,
        height: size,
        borderRadius: "4px",
        overflow: "hidden",
        flexShrink: 0,
        bgcolor: "action.hover",
        display: "grid",
        placeItems: "center",
        fontSize: size * 0.45,
        fontWeight: 700,
        color: "text.secondary",
      }}
      title={className || undefined}
    >
      {src ? (
        <Box
          component="img"
          src={src}
          alt={className || ""}
          sx={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
        />
      ) : (
        initial
      )}
    </Box>
  );
}
