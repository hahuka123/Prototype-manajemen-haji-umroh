import React from 'react';

export default function StatCard({ 
  title, 
  value, 
  subtext, 
  icon, 
  variant = 'primary' 
}) {
  const iconElement = React.isValidElement(icon)
    ? icon
    : icon
      ? React.createElement(icon, { size: 24, 'aria-hidden': true })
      : null;

  return (
    <div className={`stat-card variant-${variant}`}>
      <div className="stat-info">
        <span className="stat-label">{title}</span>
        <span className="stat-value">{value}</span>
        {subtext && <span className="stat-subtext">{subtext}</span>}
      </div>
      {iconElement && (
        <div className="stat-icon-wrapper">
          {iconElement}
        </div>
      )}
    </div>
  );
}
