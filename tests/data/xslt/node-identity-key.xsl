<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f"
  exclude-result-prefixes="f">
<!-- a step a[@id = value] whose value makes a new document at every
     evaluation: once per child, in document order. The documents are
     numbered as they are made (generate-id d2, d3, ... here as in
     Saxon): every child of a group has the identifier of the first
     document its step makes, so exactly one matches (a value made once
     for all children would match all 16). -->
<xsl:output method="text"/>
<xsl:function name="f:doc"><xsl:sequence select="parse-xml('&lt;x/>')"/></xsl:function>
<xsl:function name="f:tmp"><xsl:document><a/></xsl:document></xsl:function>
<xsl:template match="/">
<xsl:value-of select="count(/r/g1/a[@id = generate-id(f:doc())])"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(/r/g2/a[@id = generate-id(parse-xml('&lt;x/>'))])"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(/r/g3/a[@id = generate-id(json-to-xml('1'))])"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(/r/g4/a[@id = generate-id(f:tmp())])"/>
</xsl:template>
</xsl:stylesheet>
