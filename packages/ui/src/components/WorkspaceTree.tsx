import React, { useState } from 'react';
import { ChevronDown, ChevronRight, FileCode, Folder, Plus } from 'lucide-react';
import type { WorkspaceTreeNode } from '../desktopTypes.js';

interface WorkspaceTreeProps {
  nodes: WorkspaceTreeNode[];
  activeFile: string | null;
  onOpenFile: (relativePath: string) => void;
  onAttachFile: (relativePath: string) => void;
}

const TreeRow: React.FC<{
  node: WorkspaceTreeNode;
  depth: number;
  activeFile: string | null;
  onOpenFile: (rel: string) => void;
  onAttachFile: (rel: string) => void;
}> = ({ node, depth, activeFile, onOpenFile, onAttachFile }) => {
  const [expanded, setExpanded] = useState(depth < 1);

  if (node.kind === 'dir') {
    return (
      <div>
        <div
          className="tree-row"
          style={{ paddingLeft: 8 + depth * 12 }}
          onClick={() => setExpanded((v) => !v)}
        >
          {expanded ? <ChevronDown size={12} /> : <ChevronRight size={12} />}
          <Folder size={13} color="#60a5fa" style={{ flexShrink: 0 }} />
          <span className="tree-name">{node.name}</span>
        </div>
        {expanded &&
          node.children?.map((child) => (
            <TreeRow
              key={child.relativePath}
              node={child}
              depth={depth + 1}
              activeFile={activeFile}
              onOpenFile={onOpenFile}
              onAttachFile={onAttachFile}
            />
          ))}
      </div>
    );
  }

  const isActive = activeFile === node.relativePath;
  return (
    <div
      className={`tree-row ${isActive ? 'active' : ''}`}
      style={{ paddingLeft: 20 + depth * 12 }}
      onClick={() => onOpenFile(node.relativePath)}
    >
      <FileCode size={13} color="var(--text-muted)" style={{ flexShrink: 0 }} />
      <span className="tree-name" title={node.relativePath}>
        {node.name}
      </span>
      <button
        type="button"
        className="tree-attach-btn"
        title={`Прикрепить @${node.relativePath} в чат`}
        onClick={(e) => {
          e.stopPropagation();
          onAttachFile(node.relativePath);
        }}
      >
        <Plus size={12} />
      </button>
    </div>
  );
};

export const WorkspaceTree: React.FC<WorkspaceTreeProps> = ({
  nodes,
  activeFile,
  onOpenFile,
  onAttachFile,
}) => {
  if (nodes.length === 0) {
    return (
      <div style={{ padding: '12px 10px', fontSize: 12, color: 'var(--text-muted)' }}>
        Папка пуста или не выбрана.
      </div>
    );
  }

  return (
    <div className="tree-root">
      {nodes.map((n) => (
        <TreeRow
          key={n.relativePath}
          node={n}
          depth={0}
          activeFile={activeFile}
          onOpenFile={onOpenFile}
          onAttachFile={onAttachFile}
        />
      ))}
    </div>
  );
};
