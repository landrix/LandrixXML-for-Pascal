<?xml version="1.0" encoding="UTF-8"?>
<!-- copy-of() and snapshot() are no functions of a static expression
     (XSLT 3.0 9.7; Saxon says they are available) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="s" static="yes" select="function-available('copy-of', 1), function-available('snapshot', 1)"/>
  <xsl:template match="/">
    <out static="{$s}" dynamic="{function-available('copy-of', 1), function-available('snapshot', 1)}">
      <xsl:attribute name="use-when" use-when="function-available('copy-of', 0)">true</xsl:attribute>
    </out>
  </xsl:template>
</xsl:stylesheet>
