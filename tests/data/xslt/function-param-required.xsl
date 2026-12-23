<?xml version="1.0" encoding="UTF-8"?>
<!-- required="yes" on the parameter of a stylesheet function, override
     and override-extension-function with the same value (XSLT 3.0) -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:f" override="yes" override-extension-function="1">
    <xsl:param name="x" required="yes"/>
    <xsl:sequence select="$x + 1"/>
  </xsl:function>
  <xsl:template match="/"><out><xsl:value-of select="f:f(1)"/></out></xsl:template>
</xsl:stylesheet>
