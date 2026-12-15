<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:j="http://www.w3.org/2005/xpath-functions" exclude-result-prefixes="j">
<!-- json-to-xml gives a document in the XML representation of JSON:
     copied into the result, its nodes matched by templates and read
     with paths -->
<xsl:output method="xml" omit-xml-declaration="yes"/>
<xsl:variable name="d" select="json-to-xml('{&quot;a&quot;:[1,true,null,&quot;x\\y&quot;],&quot;b&quot;:{&quot;c&quot;:-0.5e2}}', map{'escape':true()})"/>
<xsl:template match="/">
<r>
<xsl:copy-of select="$d"/>
<xsl:apply-templates select="$d//j:*"/>
<n><xsl:value-of select="$d/j:map/j:map[@key = 'b']/j:number, count($d//j:array/*), function-available('json-to-xml', 2)"/></n>
<e><xsl:value-of select="json-to-xml('[1,]', map{'liberal':true()})/*/*"/></e>
</r>
</xsl:template>
<xsl:template match="j:string[@escaped]"><s k="{local-name()}" v="{.}"/></xsl:template>
<xsl:template match="j:*[@key]"><k name="{@key}" type="{local-name()}"/></xsl:template>
<xsl:template match="j:*"/>
</xsl:stylesheet>
