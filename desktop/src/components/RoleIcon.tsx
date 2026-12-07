import Box from "@mui/material/Box";

type RoleId = "tank" | "healer" | "dps";

const ROLE_TITLE: Record<RoleId, string> = {
  tank: "坦克",
  healer: "治疗",
  dps: "伤害",
};

/** 仿 LFG 职责色：蓝盾 / 绿十字 / 红剑 */
function RoleSvg({ role, size }: { role: RoleId; size: number }) {
  if (role === "tank") {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden>
        <path
          fill="#4A90D9"
          d="M12 2c-1.2 1.4-3.2 2.4-5.5 2.6v6.3c0 4.1 2.7 7.8 5.5 9.1 2.8-1.3 5.5-5 5.5-9.1V4.6C15.2 4.4 13.2 3.4 12 2z"
        />
        <path
          fill="#E8F2FC"
          d="M12 5.2c-.7.7-1.9 1.3-3.2 1.5v4.2c0 2.4 1.5 4.6 3.2 5.5 1.7-.9 3.2-3.1 3.2-5.5V6.7c-1.3-.2-2.5-.8-3.2-1.5z"
        />
      </svg>
    );
  }
  if (role === "healer") {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden>
        <circle cx="12" cy="12" r="10" fill="#2E8B57" />
        <path
          fill="#E8FFF0"
          d="M10.5 6.5h3v4h4v3h-4v4h-3v-4h-4v-3h4z"
        />
      </svg>
    );
  }
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden>
      <circle cx="12" cy="12" r="10" fill="#C45C5C" />
      <path
        fill="#FFE8E8"
        d="M7.2 8.2l1.6-1.6 3.4 2.2 1.1-1.1 1.3 1.3-1.1 1.1 2.2 3.4-1.6 1.6-2.2-3.4-3.4 2.2-1.6-1.6 2.2-3.4-1.1-1.1 1.3-1.3 1.1 1.1z"
      />
      <path fill="#FFE8E8" d="M14.8 14.2l2.4 2.4-1.2 1.2-2.4-2.4z" />
    </svg>
  );
}

export default function RoleIcon({
  role,
  size = 18,
}: {
  role: RoleId;
  size?: number;
}) {
  return (
    <Box
      sx={{
        width: size,
        height: size,
        flexShrink: 0,
        display: "grid",
        placeItems: "center",
        lineHeight: 0,
      }}
      title={ROLE_TITLE[role]}
    >
      <RoleSvg role={role} size={size} />
    </Box>
  );
}
