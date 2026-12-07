import { Outlet } from "react-router-dom";
import LocalCharList from "../components/LocalCharList";

export default function CharactersLayout() {
  return (
    <div className="split">
      <LocalCharList />
      <div className="main">
        <Outlet />
      </div>
    </div>
  );
}
