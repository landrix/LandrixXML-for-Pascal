<?xml version="1.0" encoding="UTF-8"?>
<!-- required="no" on the parameter of a stylesheet function: XTSE0020 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:f">
    <xsl:param name="x" required="no"/>
    <xsl:sequence select="$x + 1"/>
  </xsl:function>
  <xsl:template match="/"><out><xsl:value-of select="f:f(1)"/></out></xsl:template>
</xsl:stylesheet>
