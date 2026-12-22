<?xml version="1.0" encoding="UTF-8"?>
<!-- unparsed-entity-uri() and unparsed-entity-public-id() (XSLT 3.0
     20.4.2, 20.4.3) of a document without unparsed entities: the
     zero-length xs:anyURI and string, also with the document given -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:template match="/">
    <xsl:variable name="t"><r/></xsl:variable>
    <out uri="[{unparsed-entity-uri('x')}]" uri-type="{unparsed-entity-uri('x') instance of xs:anyURI}"
        id="[{unparsed-entity-public-id('x')}]" id-type="{unparsed-entity-public-id('x') instance of xs:string}"
        doc="[{unparsed-entity-uri('x', /)}][{unparsed-entity-public-id('x', /doc)}]"
        temp="[{$t/r/unparsed-entity-uri('x')}]" no-name="[{unparsed-entity-uri('a b')}]"
        available="{function-available('unparsed-entity-uri', 1)} {function-available('unparsed-entity-public-id')}"/>
  </xsl:template>
</xsl:stylesheet>
