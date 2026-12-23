<?xml version="1.0" encoding="UTF-8"?>
<!-- override and override-extension-function differ: XTSE0020 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:f" override="no" override-extension-function="yes">
    <xsl:param name="x"/>
    <xsl:sequence select="$x + 1"/>
  </xsl:function>
  <xsl:template match="/"><out><xsl:value-of select="f:f(1)"/></out></xsl:template>
</xsl:stylesheet>
