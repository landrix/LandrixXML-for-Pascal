<xsl:package name="urn:override-types" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xpath-default-namespace="urn:g">
<xsl:function name="f:map" visibility="public" as="xs:string"><xsl:param name="m" as="map(xs:string, item()*)"/><xsl:sequence select="'used'"/></xsl:function>
<xsl:function name="f:element" visibility="public"><xsl:param name="e" as="element(d)"/><xsl:sequence select="'used'"/></xsl:function>
<xsl:template name="a" visibility="public"><xsl:context-item as="item()"/>used</xsl:template>
<xsl:template name="b" visibility="public"><xsl:context-item as="item()" use="optional"/>used</xsl:template>
</xsl:package>
