<?xml version="1.0" encoding="UTF-8"?>
<!-- version 4.0: an unknown declaration and an xsl:stylesheet or
     xsl:transform inside the stylesheet are ignored with their attributes (use-when is not
     evaluated) -->
<xsl:stylesheet version="4.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/"><out>ok</out></xsl:template>
  <xsl:new-declaration use-when="no-such-function()"/>
  <xsl:stylesheet><xsl:variable name="y" other="z"/></xsl:stylesheet>
  <xsl:transform><xsl:variable name="x" other="y"/></xsl:transform>
</xsl:stylesheet>
