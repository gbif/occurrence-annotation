import { createHashRouter, RouterProvider } from 'react-router-dom';
import App from './App';
import { UserPage } from './components/UserPage';
import { ProjectsPage } from './components/ProjectsPage';
import { ProjectPage } from './components/ProjectPage';
import { RulePage } from './components/RulePage';

const router = createHashRouter([
  {
    path: "/",
    element: <App />,
  },
  {
    path: "/user/:username",
    element: <UserPage />,
  },
  {
    path: "/projects",
    element: <ProjectsPage />,
  },
  {
    path: "/project/:projectId",
    element: <ProjectPage />,
  },
  {
    path: "/rule/:ruleId",
    element: <RulePage />,
  },
]);

export default function AppRouter() {
  return <RouterProvider router={router} />;
}