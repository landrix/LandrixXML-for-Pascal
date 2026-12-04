<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<xsl:template match="/">
<r>
<a xsl:use-when="system-property#1 instance of function(xs:string) as xs:string"/>
<b xsl:use-when="function-available#1 instance of function(xs:string) as xs:boolean"/>
<c xsl:use-when="function-available#2 instance of function(xs:string, xs:integer) as xs:boolean"/>
<d xsl:use-when="element-available#1 instance of function(xs:string) as xs:boolean"/>
<e xsl:use-when="system-property#1 instance of function(*)"/>
<f xsl:use-when="static-base-uri#0 instance of function() as xs:anyURI?"/>
<g><xsl:value-of select="system-property#1 instance of function(xs:string) as xs:string, function-available#1 instance of function(xs:string) as xs:boolean"/></g>
</r>
</xsl:template>
</xsl:stylesheet>
